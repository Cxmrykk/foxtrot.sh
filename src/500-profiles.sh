# shellcheck shell=bash
# -----------------------------------------------------------------------------
#  Profiles
# -----------------------------------------------------------------------------
profiles_menu() {
  local start=0 c n v u
  local -a names uses items
  while :; do
    busy "Loading profiles$S_ELL"
    if ! api GET /v1/profiles; then msg err "$API_ERROR"; return; fi
    names=() uses=() items=()
    while IFS=$'\t' read -r v u; do
      names+=("$v"); uses+=("$u")
      if [[ $u == true ]]; then items+=("$(printf '%-32s %sin use%s' "$v" "$CY" "$C0")"); else items+=("$(printf '%-32s %sfree%s' "$v" "$CD" "$C0")"); fi
    done < <(jq -r '.profiles[] | [.name, (.inUse | tostring)] | @tsv' <<<"$API_BODY")
    n=${#names[@]}
    items+=("$CG+ Create a profile$C0")
    MENU_START=$start
    menu "Profiles" "$n profile(s) $S_SEP persistent cookies, logins, history and storage" "${items[@]}" || return
    c=$MENU_INDEX
    start=$c
    if (( c == n )); then
      screen "Create a profile"
      ask v "Profile name" "" "lowercase letters, digits, - and _ $S_SEP empty to cancel" || continue
      [[ -z $v ]] && continue
      if ! valid_name "$v"; then msg err "Profile names must match ^[a-z0-9][a-z0-9_-]{0,62}\$"; continue; fi
      busy "Creating$S_ELL"
      if api POST /v1/profiles "$(jq -nc --arg n "$v" '{name: $n}')"; then msg ok "Profile $v created."; else msg err "$API_ERROR"; fi
      continue
    fi
    v=${names[c]}
    if [[ ${uses[c]} == true ]]; then u="In use by a browser"; else u="Not in use"; fi
    menu "Profile $v" "$u" "Start a new browser with this profile" "Delete this profile" || continue
    case $MENU_INDEX in
      0) create_browser "$v" ;;
      1)
        if [[ ${uses[c]} == true ]]; then
          msg err "A browser is attached to this profile. Deleting that browser (Browsers menu) also deletes the profile."
        elif confirm "Delete profile $v?" no "Its cookies, logins, history and storage are lost for good."; then
          busy "Deleting$S_ELL"
          if api DELETE "/v1/profiles/$v"; then msg ok "Profile $v deleted."; else msg err "$API_ERROR"; fi
        fi ;;
    esac
  done
}
