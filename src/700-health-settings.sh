# shellcheck shell=bash
# -----------------------------------------------------------------------------
#  Health and settings
# -----------------------------------------------------------------------------
health_screen() {
  local out="" t0 t1
  busy "Checking $FOXTROT_URL$S_ELL"
  t0=$(date +%s%N)
  if api GET /healthz "" none; then
    t1=$(date +%s%N)
    out+="$CG$S_OK$C0 Server reachable in $(( (t1 - t0) / 1000000 )) ms: foxtrotd $(jq -r '.version' <<<"$API_BODY"), protocol $(jq -r '.protocol' <<<"$API_BODY")"$'\n'
  else
    out+="$CR$S_ERR$C0 Server: $API_ERROR"$'\n'
  fi
  if is_placeholder "$FOXTROT_APP_TOKEN"; then
    out+="$CY!$C0 No app token is configured (Settings)"$'\n'
  elif api GET /v1/browsers; then
    out+="$CG$S_OK$C0 App token works: $(jq '.browsers | length' <<<"$API_BODY") browser(s)"$'\n'
  else
    out+="$CR$S_ERR$C0 App token: $API_ERROR"$'\n'
  fi
  if [[ -n $FOXTROT_ADMIN_TOKEN ]]; then
    if api GET /v1/admin/apps "" admin; then
      out+="$CG$S_OK$C0 Admin token works: $(jq '.apps | length' <<<"$API_BODY") application(s)"$'\n'
    else
      out+="$CR$S_ERR$C0 Admin token: $API_ERROR"$'\n'
    fi
  else
    out+="${CD}- Admin token not set (only needed for Applications)$C0"$'\n'
  fi
  show_text "Server health" "$out"
}

edit_setting() { # VAR LABEL KIND(url|secret|host|dir|int)
  local __n=$1 __label=$2 __kind=$3 __v __hint=""
  screen "Change: $__label"
  [[ $__kind == host ]] && __hint="empty = the host of the server URL"
  case $__kind in
    secret)
      ask_secret __v "$__label" "empty keeps the current value" || return
      [[ -z $__v ]] && return ;;
    *) ask __v "$__label" "${!__n}" "$__hint" || return ;;
  esac
  case $__kind in
    url) if [[ ! $__v =~ ^https?://[^/[:space:]]+ ]]; then msg err "Use a URL like https://foxtrot.example.com"; return; fi
         __v=${__v%/} ;;
    int) if [[ ! $__v =~ ^[0-9]+$ ]] || (( __v < 5 )); then msg err "Enter a number of seconds (5 or more)."; return; fi ;;
    dir) __v=$(expand_path "$__v")
         if [[ ! -d $__v ]] && ! mkdir -p -- "$__v" 2>/dev/null; then msg err "Cannot create $__v"; return; fi ;;
    host) if [[ -n $__v && ! $__v =~ ^[A-Za-z0-9.:\[\]-]+$ ]]; then msg err "That is not a host name."; return; fi ;;
  esac
  printf -v "$__n" '%s' "$__v"
  [[ $__n == FOXTROT_URL ]] && set_base
  write_headers
  if confirm "Also save it into the script?" no "Otherwise it applies to this session only ($SCRIPT_PATH)"; then
    save_to_script "$__n" "$__v" && msg ok "Saved into $SCRIPT_PATH."
  fi
}

settings_menu() {
  local admin_desc
  local -a items
  while :; do
    if [[ -n $FOXTROT_ADMIN_TOKEN ]]; then admin_desc=$(mask "$FOXTROT_ADMIN_TOKEN"); else admin_desc="not set"; fi
    items=(
      "$(printf '%-18s %s' 'Server URL' "$FOXTROT_URL")"
      "$(printf '%-18s %s' 'App token' "$(is_placeholder "$FOXTROT_APP_TOKEN" && echo 'not set' || mask "$FOXTROT_APP_TOKEN")")"
      "$(printf '%-18s %s' 'Admin token' "$admin_desc")"
      "$(printf '%-18s %s' 'VNC host' "${FOXTROT_VNC_HOST:-$BASE_HOST (from the server URL)}")"
      "$(printf '%-18s %s' 'Download folder' "$FOXTROT_DOWNLOADS")"
      "$(printf '%-18s %s' 'Request timeout' "${FOXTROT_TIMEOUT}s")"
      "Test the connection"
    )
    menu "Settings" "Enter changes a value $S_SEP changes can also be saved into the script" "${items[@]}" || return
    case $MENU_INDEX in
      0) edit_setting FOXTROT_URL "Server URL" url ;;
      1) edit_setting FOXTROT_APP_TOKEN "App token" secret ;;
      2) edit_setting FOXTROT_ADMIN_TOKEN "Admin token" secret ;;
      3) edit_setting FOXTROT_VNC_HOST "VNC host" host ;;
      4) edit_setting FOXTROT_DOWNLOADS "Download folder" dir ;;
      5) edit_setting FOXTROT_TIMEOUT "Request timeout (seconds)" int ;;
      6) health_screen ;;
    esac
  done
}
