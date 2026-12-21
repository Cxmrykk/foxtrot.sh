# shellcheck shell=bash
# -----------------------------------------------------------------------------
#  Non-interactive sub-commands
# -----------------------------------------------------------------------------
usage() {
  cat <<EOF
foxtrot - terminal client for foxtrotd (${FOXTROT_URL:-no server set})

Interactive menu:
  $(basename -- "$0")                         arrow keys, Enter, type to filter, Esc to go back

Commands:
  ls                              list browsers
  new [options]                   create a browser
      --screen WxH                  screen size (default 1280x800)
      --profile NAME                persistent profile (created if missing)
      --vnc                         live viewer with the application's password
      --vnc-password PW             live viewer with its own password
      --dialogs MODE                native | accept | dismiss
      --idle SECONDS                stop after this long without sessions
      --wait                        wait until it is ready
  info ID                         browser details (JSON)
  wait ID [SECONDS]               wait until ready (default 120)
  restart ID                      restart a browser
  rm ID...                        delete browsers (and their persistent profiles)
  vnc ID [--open]                 print (or open) the viewer URL with login
  tabs ID                         list tabs
  open ID URL                     open URL in a new tab
  shot ID TAB [FILE]              save a PNG screenshot of a tab
  eval ID TAB CODE                run JavaScript in a tab (page world)
  rpc ID JSON                     send a raw command envelope
  profiles                        list profiles
  health                          check the server and the tokens
  help                            this text

Environment overrides: FOXTROT_URL, FOXTROT_APP_TOKEN, FOXTROT_ADMIN_TOKEN,
FOXTROT_VNC_HOST, FOXTROT_DOWNLOADS, FOXTROT_TIMEOUT
EOF
}

cli_die() { echo "foxtrot: ${1:-$API_ERROR}" >&2; exit 1; }
need_id() { [[ -n ${1-} ]] || cli_die "a browser id is required (see: $0 ls)"; }

cli_wait() { # BID [SECONDS]
  local bid=$1 limit=${2:-120} start=$SECONDS st
  while :; do
    api GET "/v1/browsers/$bid" || cli_die
    st=$(jq -r '.browser.state' <<<"$API_BODY")
    case $st in
      ready) echo "ready"; return 0 ;;
      crashed | stopped) echo "$st: $(jq -r '.browser.lastError // "no error recorded"' <<<"$API_BODY")" >&2; return 1 ;;
    esac
    (( SECONDS - start >= limit )) && { echo "timeout: still $st after ${limit}s" >&2; return 1; }
    sleep 1
  done
}

cli() {
  local cmd=$1
  shift
  case $cmd in
    help | -h | --help) usage ;;
    ls | list)
      api GET /v1/browsers || cli_die
      { printf 'ID\tSTATE\tSCREEN\tPROFILE\tVNC\tSESSIONS\n'
        jqr '.browsers | sort_by(.created)[] | [.id, .state, "\(.screen.width)x\(.screen.height)", (.profile // "(ephemeral)"), (if .vnc then (.vnc.port | tostring) else "-" end), (.sessions | tostring)] | @tsv' <<<"$API_BODY"
      } | table ;;
    new | create)
      local size=1280x800 profile="" vnc="" vncpw="" dialogs="" idle="" wait=0 body bid
      while (( $# )); do
        case $1 in
          --screen) [[ $# -ge 2 ]] || cli_die "--screen needs a value"; size=$2; shift 2 ;;
          --profile) [[ $# -ge 2 ]] || cli_die "--profile needs a value"; profile=$2; shift 2 ;;
          --vnc) vnc=app; shift ;;
          --vnc-password) [[ $# -ge 2 ]] || cli_die "--vnc-password needs a value"; vnc=own; vncpw=$2; shift 2 ;;
          --dialogs) [[ $# -ge 2 ]] || cli_die "--dialogs needs a value"; dialogs=$2; shift 2 ;;
          --idle) [[ $# -ge 2 ]] || cli_die "--idle needs a value"; idle=$2; shift 2 ;;
          --wait) wait=1; shift ;;
          *) cli_die "unknown option: $1" ;;
        esac
      done
      [[ -z $idle || $idle =~ ^[0-9]+$ ]] || cli_die "--idle must be a whole number of seconds"
      body=$(VNCPW=$vncpw jq -nc --arg s "$size" --arg p "$profile" --arg v "$vnc" --arg d "$dialogs" --arg i "$idle" '
        {screen: $s}
        + (if $p != "" then {profile: $p} else {} end)
        + (if $v == "app" then {vnc: true} elif $v == "own" then {vnc: {password: env.VNCPW}} else {} end)
        + (if $d != "" then {dialogs: $d} else {} end)
        + (if $i != "" then {idleTimeoutS: ($i | tonumber)} else {} end)')
      api POST /v1/browsers "$body" || cli_die
      bid=$(jq -r '.browser.id' <<<"$API_BODY")
      echo "$bid"
      if (( wait )); then cli_wait "$bid" >/dev/null || exit 1; fi ;;
    info)
      need_id "${1-}"
      api GET "/v1/browsers/$1" || cli_die
      jq '.browser' <<<"$API_BODY" ;;
    wait)
      need_id "${1-}"
      cli_wait "$1" "${2:-120}" ;;
    restart)
      need_id "${1-}"
      api POST "/v1/browsers/$1/restart" || cli_die
      echo "restarting $1" ;;
    rm | delete)
      need_id "${1-}"
      local id rc=0
      for id in "$@"; do
        if api DELETE "/v1/browsers/$id"; then echo "deleted $id"; else echo "foxtrot: $id: $API_ERROR" >&2; rc=1; fi
      done
      return $rc ;;
    vnc)
      need_id "${1-}"
      vnc_info "$1" || cli_die
      echo "$VNC_LOGIN_URL"
      if [[ ${2-} == --open ]]; then open_url "$VNC_LOGIN_URL" || cli_die "cannot open a web browser here"; fi ;;
    tabs)
      need_id "${1-}"
      api GET "/v1/browsers/$1/tabs" || cli_die
      { printf 'TAB\tACTIVE\tTITLE\tURL\n'; jqr "$TABS_JQ" <<<"$API_BODY"; } | table ;;
    open)
      need_id "${1-}"
      [[ -n ${2-} ]] || cli_die "a URL is required"
      api POST "/v1/browsers/$1/tabs" "$(jq -nc --arg u "$(normalize_url "$2")" '{url: $u, timeoutMs: 45000}')" || cli_die
      jq -r '.tab | "\(.tabId)\t\(.title)\t\(.url)"' <<<"$API_BODY" ;;
    shot)
      need_id "${1-}"
      [[ ${2-} =~ ^[0-9]+$ ]] || cli_die "a tab id is required (see: $0 tabs $1)"
      local out=${3:-foxtrot-$1-tab$2-$(date +%Y%m%d-%H%M%S).png}
      api_download "/v1/browsers/$1/tabs/$2/screenshot?format=png" "$out" || cli_die
      echo "$out" ;;
    eval)
      need_id "${1-}"
      [[ ${2-} =~ ^[0-9]+$ ]] || cli_die "a tab id is required"
      [[ -n ${3-} ]] || cli_die "code is required, e.g. 'return document.title'"
      api POST "/v1/browsers/$1/tabs/$2/exec" "$(jq -nc --arg c "$3" '{code: $c, world: "page", timeoutMs: 60000}')" || cli_die
      jq '.result' <<<"$API_BODY" ;;
    rpc)
      need_id "${1-}"
      jq -e 'type == "object" and (.type | type) == "string"' <<<"${2-}" >/dev/null 2>&1 || cli_die "JSON must be an object with a string \"type\""
      api POST "/v1/browsers/$1/rpc" "$(jq -c '. + {v: 2, id: (.id // "foxtrot-cli")}' <<<"$2")" || cli_die
      jq . <<<"$API_BODY"
      [[ $(jq -r '.type' <<<"$API_BODY") != error ]] ;;
    profiles)
      api GET /v1/profiles || cli_die
      { printf 'PROFILE\tIN USE\n'; jq -r '.profiles[] | [.name, (if .inUse then "yes" else "no" end)] | @tsv' <<<"$API_BODY"; } | table ;;
    health)
      local rc=0
      if api GET /healthz "" none; then echo "server: ok ($(jq -r '"foxtrotd \(.version), protocol \(.protocol)"' <<<"$API_BODY"))"; else echo "server: $API_ERROR"; rc=1; fi
      if api GET /v1/browsers; then echo "app token: ok ($(jq '.browsers | length' <<<"$API_BODY") browsers)"; else echo "app token: $API_ERROR"; rc=1; fi
      if [[ -n $FOXTROT_ADMIN_TOKEN ]]; then
        if api GET /v1/admin/apps "" admin; then echo "admin token: ok"; else echo "admin token: $API_ERROR"; rc=1; fi
      fi
      return $rc ;;
    *) usage >&2; return 2 ;;
  esac
}
