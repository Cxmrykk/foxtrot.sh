# shellcheck shell=bash
# -----------------------------------------------------------------------------
#  Browsers: list, state, per-browser menu, delete
# -----------------------------------------------------------------------------
browsers_menu() {
  local start=0 c n id st w h prof vnc ses
  local -a ids items
  while :; do
    busy "Loading browsers$S_ELL"
    if ! api GET /v1/browsers; then msg err "$API_ERROR"; return; fi
    ids=() items=()
    while IFS=$'\t' read -r id st w h prof vnc ses; do
      ids+=("$id")
      items+=("$(printf '%-14s %s %5sx%-5s %-20s %-10s %s' "$id" "$(state_fmt "$st")" "$w" "$h" "$prof" "$vnc" "$ses")")
    done < <(jqr '.browsers | sort_by(.created)[] | [.id, .state, (.screen.width|tostring), (.screen.height|tostring), (.profile // "(ephemeral)"), (if .vnc then "vnc:\(.vnc.port)" else "-" end), "\(.sessions) ws"] | @tsv' <<<"$API_BODY")
    n=${#ids[@]}
    items+=("$CG+ Create a new browser$C0" "$S_REF Refresh")
    MENU_START=$start
    menu "Browsers" "$n browser(s) $S_SEP Enter opens one" "${items[@]}" || return
    c=$MENU_INDEX
    start=$c
    if (( c < n )); then
      browser_menu "${ids[c]}"
    elif (( c == n )); then
      create_browser
    fi
  done
}

wait_ready() { # BID [SECONDS]
  local bid=$1 limit=${2:-120} start=$SECONDS st err spin='|/-\' i=0 k
  screen "Waiting for $bid" "Press any key to stop waiting"
  printf '\n'
  while :; do
    if ! api GET "/v1/browsers/$bid"; then msg err "$API_ERROR"; return 1; fi
    st=$(jq -r '.browser.state' <<<"$API_BODY")
    case $st in
      ready)
        printf '\r\e[K  %s%s%s Ready after %ss\n' "$CG" "$S_OK" "$C0" "$(( SECONDS - start ))"
        sleep 0.7
        return 0 ;;
      crashed | stopped)
        err=$(jq -r '.browser.lastError // ""' <<<"$API_BODY")
        msg err "The browser is $st.${err:+ Last error: $err}"
        return 1 ;;
    esac
    if (( SECONDS - start >= limit )); then msg err "Still $st after ${limit}s."; return 1; fi
    printf '\r\e[K  %s%s%s  %s%s %ss' "$CC" "${spin:i++%4:1}" "$C0" "$st" "$S_ELL" "$(( SECONDS - start ))"
    if IFS= read -rsn1 -t 1 k </dev/tty; then return 1; fi
  done
}

ensure_ready() { # BID
  local st
  if ! api GET "/v1/browsers/$1"; then msg err "$API_ERROR"; return 1; fi
  st=$(jq -r '.browser.state' <<<"$API_BODY")
  [[ $st == ready ]] && return 0
  case $st in
    stopped | crashed)
      confirm "Browser $1 is $st. Restart it now?" yes || return 1
      busy "Restarting $1$S_ELL"
      if ! api POST "/v1/browsers/$1/restart"; then msg err "$API_ERROR"; return 1; fi
      wait_ready "$1" ;;
    *)
      confirm "Browser $1 is $st. Wait until it is ready?" yes || return 1
      wait_ready "$1" ;;
  esac
}

browser_menu() {
  local bid=$1 info st sub start=0 act has_vnc
  local -a acts
  while :; do
    busy "Loading $bid$S_ELL"
    if ! api GET "/v1/browsers/$bid"; then msg err "$API_ERROR"; return; fi
    info=$API_BODY
    st=$(jq -r '.browser.state' <<<"$info")
    has_vnc=$(jq -r 'if .browser.vnc then 1 else 0 end' <<<"$info")
    sub=$(jq -r --arg s " $S_SEP " '.browser | "\(.screen.width)x\(.screen.height)\($s)\(.profile // "ephemeral profile")\($s)\(.sessions) live session(s)" + (if .vnc then "\($s)viewer on port \(.vnc.port)" else "" end) + (if .lastError then "\($s)last error: \(.lastError)" else "" end)' <<<"$info")
    acts=("Tabs" "Open a URL in a new tab")
    (( has_vnc )) && acts+=("Watch live in your web browser (VNC)" "Show / copy the VNC login")
    acts+=("Cookies" "Containers" "Registered scripts" "Modules" "Trusted mouse & keyboard input"
      "Run JavaScript in the extension background" "Send a raw command (RPC)" "Capabilities"
      "Details (JSON)" "Wait until ready" "Restart" "Delete")
    MENU_START=$start
    menu "Browser $bid   $(state_fmt "$st")" "$sub" "${acts[@]}" || return
    start=$MENU_INDEX
    act=${acts[MENU_INDEX]}
    case $act in
      "Tabs") ensure_ready "$bid" && tabs_menu "$bid" ;;
      "Open a URL in a new tab") ensure_ready "$bid" && open_tab_flow "$bid" ;;
      "Watch live"*) vnc_open "$bid" ;;
      "Show / copy"*) vnc_show "$bid" ;;
      "Cookies") ensure_ready "$bid" && cookies_menu "$bid" ;;
      "Containers") ensure_ready "$bid" && containers_menu "$bid" ;;
      "Registered scripts") ensure_ready "$bid" && scripts_menu "$bid" ;;
      "Modules") ensure_ready "$bid" && modules_menu "$bid" ;;
      "Trusted mouse"*) ensure_ready "$bid" && input_menu "$bid" ;;
      "Run JavaScript in the extension"*) ensure_ready "$bid" && ext_eval_flow "$bid" ;;
      "Send a raw command"*) raw_rpc_flow "$bid" ;;
      "Capabilities") capabilities_screen "$bid" ;;
      "Details (JSON)") show_text "Details of $bid" "$(jq -C '.browser' <<<"$info")" ;;
      "Wait until ready") wait_ready "$bid" ;;
      "Restart")
        if confirm "Restart $bid?" no "Open tabs are closed; the profile is kept. VNC passwords are re-read."; then
          busy "Restarting $bid$S_ELL"
          if api POST "/v1/browsers/$bid/restart"; then wait_ready "$bid"; else msg err "$API_ERROR"; fi
        fi ;;
      "Delete") delete_browser "$bid" "$info" && return ;;
    esac
  done
}

delete_browser() { # BID INFO_JSON
  local bid=$1 prof warn
  prof=$(jq -r '.browser.profile // empty' <<<"$2")
  warn="The browser and its working files are wiped."
  [[ -n $prof ]] && warn+=" Its persistent profile \"$prof\" is deleted too (cookies, logins, history)."
  confirm "Delete browser $bid?" no "$warn" || return 1
  busy "Deleting $bid$S_ELL"
  if api DELETE "/v1/browsers/$bid"; then msg ok "Deleted $bid."; return 0; fi
  msg err "$API_ERROR"
  return 1
}
