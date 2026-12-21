# shellcheck shell=bash
# -----------------------------------------------------------------------------
#  Containers
# -----------------------------------------------------------------------------
containers_menu() {
  local bid=$1 c n id name color icon
  local -a ids names items
  while :; do
    busy "Loading containers$S_ELL"
    if ! api GET "/v1/browsers/$bid/contexts"; then msg err "$API_ERROR"; return; fi
    ids=() names=() items=()
    while IFS=$'\t' read -r id name color icon; do
      ids+=("$id"); names+=("$name")
      items+=("$(printf '%-24s %-10s %-12s %s' "$name" "$color" "$icon" "$CD$id$C0")")
    done < <(jqr '.contexts[] | [.cookieStoreId, (.name | nz), (.color | nz), (.icon | nz)] | @tsv' <<<"$API_BODY")
    n=${#ids[@]}
    items+=("$CG+ Create a container$C0")
    menu "Containers $S_SEP $bid" "Separate cookie jars inside one browser (Firefox containers)" "${items[@]}" || return
    c=$MENU_INDEX
    if (( c == n )); then
      container_create "$bid"
      continue
    fi
    menu "Container: ${names[c]}" "${ids[c]}" "Open a URL in this container" "Delete this container" || continue
    case $MENU_INDEX in
      0) open_tab_flow "$bid" "${ids[c]}" ;;
      1) if confirm "Delete container \"${names[c]}\"?" no "Its tabs are closed and its cookies are deleted."; then
           busy "Deleting$S_ELL"
           if api DELETE "/v1/browsers/$bid/contexts/${ids[c]}"; then msg ok "Container deleted."; else msg err "$API_ERROR"; fi
         fi ;;
    esac
  done
}

container_create() { # BID
  local name color icon
  screen "Create a container"
  ask_req name "Container name" "" "e.g. Work, Account 2 $S_SEP empty to cancel" || return
  choose color "Color" "$name" blue turquoise green yellow orange red pink purple toolbar || return
  choose icon "Icon" "$name" circle fingerprint briefcase dollar cart gift vacation food fruit pet tree chill fence || return
  busy "Creating$S_ELL"
  if api POST "/v1/browsers/$1/contexts" "$(jq -nc --arg n "$name" --arg c "$color" --arg i "$icon" '{name: $n, color: $c, icon: $i}')"; then
    msg ok "Container \"$name\" created ($(jq -r '.context.cookieStoreId' <<<"$API_BODY"))."
  else
    msg err "$API_ERROR"
  fi
}
