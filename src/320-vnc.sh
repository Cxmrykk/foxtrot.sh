# shellcheck shell=bash
# -----------------------------------------------------------------------------
#  VNC live viewer
# -----------------------------------------------------------------------------
vnc_info() { # BID -> VNC_URL VNC_LOGIN_URL VNC_USER VNC_PASS
  local host=${FOXTROT_VNC_HOST:-$BASE_HOST} scheme port
  api GET "/v1/browsers/$1" || return 1
  if ! jq -e '.browser.vnc' <<<"$API_BODY" >/dev/null 2>&1; then
    API_ERROR="this browser has no live viewer (create it with VNC on)"
    return 1
  fi
  scheme=$(jq -r '.browser.vnc.scheme' <<<"$API_BODY")
  port=$(jq -r '.browser.vnc.port' <<<"$API_BODY")
  VNC_USER=$(jq -r '.browser.vnc.username' <<<"$API_BODY")
  VNC_PASS=$(jq -r '.browser.vnc.password' <<<"$API_BODY")
  VNC_URL="$scheme://$host:$port/"
  VNC_LOGIN_URL="$scheme://$(urlencode "$VNC_USER"):$(urlencode "$VNC_PASS")@$host:$port/"
}

vnc_open() {
  busy "Looking up the viewer$S_ELL"
  if ! vnc_info "$1"; then msg err "$API_ERROR"; return; fi
  if open_url "$VNC_LOGIN_URL"; then
    msg ok "Opening $VNC_URL in your web browser$S_ELL"
  else
    vnc_show "$1"
  fi
}

vnc_show() {
  local -a acts
  busy "Looking up the viewer$S_ELL"
  if ! vnc_info "$1"; then msg err "$API_ERROR"; return; fi
  while :; do
    acts=(
      "$(printf '%-12s %s' 'Viewer URL' "$VNC_URL")"
      "$(printf '%-12s %s' 'User' "$VNC_USER")"
      "$(printf '%-12s %s' 'Password' "$VNC_PASS")"
      "$(printf '%-12s %s' 'Login URL' "$VNC_LOGIN_URL")"
      "Open it in your web browser"
      "Back"
    )
    menu "Live viewer of $1" "Enter copies a value $S_SEP the viewer port must be reachable from your computer" "${acts[@]}" || return
    case $MENU_INDEX in
      0) copy_msg "$VNC_URL" ;;
      1) copy_msg "$VNC_USER" ;;
      2) copy_msg "$VNC_PASS" ;;
      3) copy_msg "$VNC_LOGIN_URL" ;;
      4) if open_url "$VNC_LOGIN_URL"; then msg ok "Opening $VNC_URL$S_ELL"; else msg err "No graphical web browser found here (xdg-open). Copy the login URL instead."; fi ;;
      5) return ;;
    esac
  done
}
