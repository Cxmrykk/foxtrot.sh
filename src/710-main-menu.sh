# shellcheck shell=bash
# -----------------------------------------------------------------------------
#  First run and main menu
# -----------------------------------------------------------------------------
first_run() {
  local v
  if [[ -z $FOXTROT_URL ]]; then
    screen "Welcome to foxtrot" "No server is configured yet"
    while :; do
      ask v "Server URL" "https://" "e.g. https://foxtrot.example.com $S_SEP empty to quit" || exit 0
      [[ -z $v || $v == "https://" ]] && exit 0
      [[ $v =~ ^https?://[^/[:space:]]+ ]] && break
      printf '  %s%s Use a URL like https://foxtrot.example.com%s\n' "$CR" "$S_ERR" "$C0"
    done
    FOXTROT_URL=${v%/}
    set_base
    if confirm "Save this server URL into the script?" yes "So you are not asked again ($SCRIPT_PATH)"; then
      save_to_script FOXTROT_URL "$FOXTROT_URL" && msg ok "Saved."
    fi
  fi
  is_placeholder "$FOXTROT_APP_TOKEN" || return 0
  screen "Welcome to foxtrot" "No app token is configured yet"
  printf '\n  Paste the application token for %s.\n  %sIt is the "token" returned when the application was created.%s\n' "$FOXTROT_URL" "$CD" "$C0"
  ask_secret v "App token" "empty to skip (for admin-only use)" || return 0
  [[ -z $v ]] && return 0
  FOXTROT_APP_TOKEN=$v
  write_headers
  if confirm "Save this token into the script?" yes "So you are not asked again ($SCRIPT_PATH)"; then
    save_to_script FOXTROT_APP_TOKEN "$v" && msg ok "Saved."
  fi
}

main_menu() {
  local start=0
  local -a acts=("Browsers" "Create a new browser" "Profiles" "Blobs (stored files)" "Applications (admin)" "Server health" "Settings" "Quit")
  while :; do
    MENU_START=$start
    if ! menu "Main menu" "$FOXTROT_URL" "${acts[@]}"; then
      confirm "Quit foxtrot?" yes && return
      continue
    fi
    start=$MENU_INDEX
    case $MENU_INDEX in
      0) browsers_menu ;;
      1) create_browser ;;
      2) profiles_menu ;;
      3) blobs_menu ;;
      4) admin_menu ;;
      5) health_screen ;;
      6) settings_menu ;;
      7) return ;;
    esac
  done
}
