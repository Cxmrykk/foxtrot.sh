# shellcheck shell=bash
# -----------------------------------------------------------------------------
#  Cookies
# -----------------------------------------------------------------------------
pick_container() { # BID -> PICKED_STORE / PICKED_STORE_NAME
  local id name
  local -a ids=("") names=("default container") items=("Default container")
  busy "Loading containers$S_ELL"
  if ! api GET "/v1/browsers/$1/contexts"; then msg err "$API_ERROR"; return 1; fi
  while IFS=$'\t' read -r id name; do
    ids+=("$id"); names+=("$name"); items+=("$(printf '%-24s %s' "$name" "$CD$id$C0")")
  done < <(jqr '.contexts[] | [.cookieStoreId, (.name | nz)] | @tsv' <<<"$API_BODY")
  menu "Choose a container" "Cookies are kept separately per container" "${items[@]}" || return 1
  PICKED_STORE=${ids[MENU_INDEX]}
  PICKED_STORE_NAME=${names[MENU_INDEX]}
}

cookies_list() { # BID STORE DOMAIN
  local out count
  busy "Loading cookies$S_ELL"
  if ! api GET "/v1/browsers/$1/cookies$(qs cookieStoreId "$2" domain "$3")"; then msg err "$API_ERROR"; return; fi
  count=$(jq '.cookies | length' <<<"$API_BODY")
  if (( count == 0 )); then msg info "No cookies${3:+ for $3}."; return; fi
  out=$({
    printf 'DOMAIN\tNAME\tVALUE\tPATH\tFLAGS\tEXPIRES\n'
    jqr '.cookies | sort_by(.domain, .name)[] | [.domain, .name,
      ((.value // "") | if length > 40 then .[0:40] + "..." else . end | nz), (.path | nz),
      ([(if .secure then "secure" else empty end), (if .httpOnly then "httpOnly" else empty end), (if (.sameSite // "") != "" then .sameSite else empty end)] | join(",") | nz),
      (if .session then "session" else (.expirationDate | day) end)] | @tsv' <<<"$API_BODY"
  } | table)
  show_text "$count cookie(s)${3:+ for $3}" "$out"
}

cookie_set() { # BID STORE
  local url name value domain days http=0 body
  screen "Set a cookie"
  ask_req url "Page URL the cookie belongs to" "" "e.g. https://example.com/ $S_SEP empty to cancel" || return
  url=$(normalize_url "$url")
  ask_req name "Cookie name" "" "empty to cancel" || return
  ask value "Value" "" "" || return
  ask domain "Domain (optional)" "" "e.g. .example.com to include subdomains $S_SEP empty = this host only" || return
  ask days "Expires in how many days?" "" "empty = session cookie" || return
  if [[ -n $days && ! $days =~ ^[0-9]+([.][0-9]+)?$ ]]; then msg err "Days must be a number."; return; fi
  confirm "Make it HttpOnly (hidden from page JavaScript)?" no "$name" && http=1
  body=$(jq -nc --arg u "$url" --arg n "$name" --arg v "$value" --arg d "$domain" --arg days "$days" --argjson h "$http" --arg s "$2" '
    {cookie: ({url: $u, name: $n, value: $v, httpOnly: ($h == 1), secure: ($u | startswith("https://"))}
      + (if $d != "" then {domain: $d} else {} end)
      + (if $days != "" then {expirationDate: (now + ($days | tonumber) * 86400 | floor)} else {} end))}
    + (if $s != "" then {cookieStoreId: $s} else {} end)')
  busy "Setting the cookie$S_ELL"
  if api POST "/v1/browsers/$1/cookies" "$body"; then msg ok "Cookie $name set."; else msg err "$API_ERROR"; fi
}

cookies_menu() {
  local bid=$1 store="" store_name="default container" domain name file ok fail line
  local -a acts
  while :; do
    acts=("Container: $store_name" "List all cookies" "List the cookies of a domain" "Set a cookie" "Remove a cookie by name"
      "Clear the cookies of a domain" "Clear ALL cookies in this container" "Export cookies to a JSON file" "Import cookies from a JSON file")
    menu "Cookies $S_SEP $bid" "Each action works on the container shown on the first line" "${acts[@]}" || return
    case $MENU_INDEX in
      0) if pick_container "$bid"; then store=$PICKED_STORE store_name=$PICKED_STORE_NAME; fi ;;
      1) cookies_list "$bid" "$store" "" ;;
      2) screen "Cookies of a domain"
         ask_req domain "Domain" "" "e.g. example.com (subdomains included) $S_SEP empty to cancel" && cookies_list "$bid" "$store" "$domain" ;;
      3) cookie_set "$bid" "$store" ;;
      4) screen "Remove a cookie"
         ask_req name "Cookie name" "" "empty to cancel" || continue
         ask domain "Domain (optional)" "" "empty = every cookie with this name" || continue
         busy "Removing$S_ELL"
         if api DELETE "/v1/browsers/$bid/cookies$(qs name "$name" domain "$domain" cookieStoreId "$store")"; then
           msg ok "Removed $(jq -r '.removed' <<<"$API_BODY") cookie(s)."
         else msg err "$API_ERROR"; fi ;;
      5) screen "Clear the cookies of a domain"
         ask_req domain "Domain" "" "subdomains included $S_SEP empty to cancel" || continue
         confirm "Delete every cookie of $domain?" no "in the $store_name" || continue
         busy "Clearing$S_ELL"
         if api DELETE "/v1/browsers/$bid/cookies$(qs domain "$domain" cookieStoreId "$store")"; then
           msg ok "Removed $(jq -r '.removed' <<<"$API_BODY") cookie(s)."
         else msg err "$API_ERROR"; fi ;;
      6) confirm "Delete ALL cookies in the $store_name?" no "Every site in this container is logged out." || continue
         busy "Clearing$S_ELL"
         if api DELETE "/v1/browsers/$bid/cookies$(qs cookieStoreId "$store")"; then
           msg ok "Removed $(jq -r '.removed' <<<"$API_BODY") cookie(s)."
         else msg err "$API_ERROR"; fi ;;
      7) screen "Export cookies"
         ask_save file "Save to" "$FOXTROT_DOWNLOADS/cookies-$bid-$(date +%Y%m%d-%H%M%S).json" || continue
         busy "Exporting$S_ELL"
         if api GET "/v1/browsers/$bid/cookies$(qs cookieStoreId "$store")"; then
           if jq '.cookies' <<<"$API_BODY" >"$file"; then msg ok "Saved $(jq '.cookies | length' <<<"$API_BODY") cookie(s) to $file"; else msg err "Could not write $file"; fi
         else msg err "$API_ERROR"; fi ;;
      8) screen "Import cookies" "Accepts this tool's export format and most browser cookie-export JSON"
         ask_file file "JSON file (an array of cookies)" || continue
         if ! jq -e 'type == "array"' "$file" >/dev/null 2>&1; then msg err "The file must contain a JSON array of cookies."; continue; fi
         ok=0 fail=0
         while IFS= read -r line; do
           busy "Importing cookies$S_ELL ($ok done, $fail failed)"
           if api POST "/v1/browsers/$bid/cookies" "$(jq -c --arg s "$store" '{cookie: .} + (if $s != "" then {cookieStoreId: $s} else {} end)' <<<"$line")"; then
             ok=$(( ok + 1 ))
           else
             fail=$(( fail + 1 ))
           fi
         done < <(jq -c "$COOKIE_IMPORT_JQ" "$file")
         msg info "Imported $ok cookie(s), $fail failed." ;;
    esac
  done
}
