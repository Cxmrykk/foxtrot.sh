# shellcheck shell=bash
# -----------------------------------------------------------------------------
#  Applications (admin)
# -----------------------------------------------------------------------------
ensure_admin_token() {
  local v
  [[ -n $FOXTROT_ADMIN_TOKEN ]] && return 0
  screen "Admin token needed" "Applications are managed with the server's admin token (FOXTROTD_ADMIN_TOKEN)"
  ask_secret v "Admin token" "kept for this session only (Settings can save it) $S_SEP empty to cancel" || return 1
  [[ -z $v ]] && return 1
  FOXTROT_ADMIN_TOKEN=$v
  write_headers
}

secret_actions() { # TITLE TOKEN [NOTE]
  local title=$1 tok=$2 note=${3:-Shown only once. Store it somewhere safe.}
  while :; do
    menu "$title" "$note" "Token: $tok" "Copy it to the clipboard" "Use it in this session" "Save it into this script (FOXTROT_APP_TOKEN)" "Done" || return
    case $MENU_INDEX in
      0 | 1) copy_msg "$tok" ;;
      2) FOXTROT_APP_TOKEN=$tok; write_headers; msg ok "This session now uses the new token." ;;
      3) if save_to_script FOXTROT_APP_TOKEN "$tok"; then FOXTROT_APP_TOKEN=$tok; write_headers; msg ok "Saved into $SCRIPT_PATH and in use now."; fi ;;
      4) return ;;
    esac
  done
}

show_vnc_password() { # APP PASSWORD
  while :; do
    menu "New VNC password for $1" "Running browsers use it after their next restart" "Password: $2" "Copy it" "Done" || return
    case $MENU_INDEX in
      0 | 1) copy_msg "$2" ;;
      2) return ;;
    esac
  done
}

app_create() {
  local name mb mp mg body tok vpw
  screen "Create an application" "An application is a tenant with its own token, browsers, profiles and blobs"
  ask_req name "Application name" "" "lowercase letters, digits, - and _ $S_SEP empty to cancel" || return
  if ! valid_name "$name"; then msg err "Names must match ^[a-z0-9][a-z0-9_-]{0,62}\$"; return; fi
  ask_int mb "Maximum browsers" "" "empty = server default" || return
  ask_int mp "Maximum profiles" "" "empty = server default" || return
  ask mg "Maximum blob storage in GB" "" "empty = server default (1 GB)" || return
  if [[ -n $mg && ! $mg =~ ^[0-9]+([.][0-9]+)?$ ]]; then msg err "Enter a number of gigabytes."; return; fi
  body=$(jq -nc --arg n "$name" --arg b "$mb" --arg p "$mp" --arg g "$mg" '
    {name: $n, quotas: ({}
      + (if $b != "" then {maxBrowsers: ($b | tonumber)} else {} end)
      + (if $p != "" then {maxProfiles: ($p | tonumber)} else {} end)
      + (if $g != "" then {maxBlobBytes: (($g | tonumber) * 1073741824 | floor)} else {} end))}
    | if .quotas == {} then del(.quotas) else . end')
  busy "Creating $name$S_ELL"
  if ! api POST /v1/admin/apps "$body" admin; then msg err "$API_ERROR"; return; fi
  tok=$(jq -r '.token' <<<"$API_BODY")
  vpw=$(jq -r '.vncPassword' <<<"$API_BODY")
  secret_actions "Application $name created" "$tok" "The token is shown only once. VNC password: $vpw (also shown on /admin)"
}

app_menu() { # NAME
  local name=$1 v
  local -a acts=("Rotate its API token" "Generate a new VNC password" "Set a VNC password" "Delete the application")
  while :; do
    menu "Application $name" "Admin actions" "${acts[@]}" || return
    case $MENU_INDEX in
      0)
        confirm "Rotate the token of $name?" no "The current token stops working immediately, everywhere it is used." || continue
        busy "Rotating$S_ELL"
        if api POST "/v1/admin/apps/$name/token" "" admin; then
          secret_actions "New token for $name" "$(jq -r '.token' <<<"$API_BODY")" "Shown only once. If this script used the old token, use or save the new one."
        else
          msg err "$API_ERROR"
        fi ;;
      1)
        confirm "Generate a new VNC password for $name?" yes "Running browsers keep the old password until they restart." || continue
        busy "Generating$S_ELL"
        if api POST "/v1/admin/apps/$name/vnc-password" '{}' admin; then
          show_vnc_password "$name" "$(jq -r '.vncPassword' <<<"$API_BODY")"
        else
          msg err "$API_ERROR"
        fi ;;
      2)
        screen "Set the VNC password of $name"
        ask_secret v "New VNC password" "6-64 printable characters, no spaces $S_SEP empty to cancel" || continue
        [[ -z $v ]] && continue
        if ! valid_vnc_pw "$v"; then msg err "VNC passwords are 6-64 printable ASCII characters without spaces."; continue; fi
        busy "Saving$S_ELL"
        if api POST "/v1/admin/apps/$name/vnc-password" "$(VP=$v jq -nc '{password: env.VP}')" admin; then
          msg ok "VNC password set. Restart running browsers to apply it."
        else
          msg err "$API_ERROR"
        fi ;;
      3)
        screen "Delete application $name" "Every browser of $name is stopped and wiped, with all its profiles and blobs."
        ask v "Type the application name to confirm" "" "empty to cancel" || continue
        if [[ $v == "$name" ]]; then
          busy "Deleting $name$S_ELL"
          if api DELETE "/v1/admin/apps/$name" "" admin; then msg ok "Application $name deleted."; return; fi
          msg err "$API_ERROR"
        elif [[ -n $v ]]; then
          msg err "The name did not match; nothing was deleted."
        fi ;;
    esac
  done
}

admin_menu() {
  local c n start=0 v b p s d
  local -a names items
  ensure_admin_token || return
  while :; do
    busy "Loading applications$S_ELL"
    if ! api GET /v1/admin/apps "" admin; then
      msg err "$API_ERROR"
      if [[ $API_STATUS == 401 ]]; then FOXTROT_ADMIN_TOKEN=""; write_headers; fi
      return
    fi
    names=() items=()
    while IFS=$'\t' read -r v b p s d; do
      names+=("$v")
      items+=("$(printf '%-24s max %s browsers, %s profiles, %s blobs   %screated %s%s' "$v" "$b" "$p" "$s" "$CD" "$d" "$C0")")
    done < <(jqr '.apps | sort_by(.name)[] | [.name, (.quotas.maxBrowsers | tostring), (.quotas.maxProfiles | tostring), (.quotas.maxBlobBytes | hs), (.created | day)] | @tsv' <<<"$API_BODY")
    n=${#names[@]}
    items+=("$CG+ Create an application$C0")
    MENU_START=$start
    menu "Applications (admin)" "$n application(s) $S_SEP each has its own token, browsers, profiles and blobs" "${items[@]}" || return
    c=$MENU_INDEX
    start=$c
    if (( c == n )); then app_create; else app_menu "${names[c]}"; fi
  done
}
