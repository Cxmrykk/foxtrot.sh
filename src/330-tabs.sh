# shellcheck shell=bash
# -----------------------------------------------------------------------------
#  Tabs: list, pick, open, per-tab menu, navigate, screenshot
# -----------------------------------------------------------------------------
tab_rows() { # BID -> TAB_IDS / TAB_ITEMS
  local tid act title url mark
  TAB_IDS=() TAB_ITEMS=()
  api GET "/v1/browsers/$1/tabs" || return 1
  while IFS=$'\t' read -r tid act title url; do
    if [[ $act == '*' ]]; then mark="$CG$S_DOT$C0"; else mark=' '; fi
    TAB_IDS+=("$tid")
    TAB_ITEMS+=("$(printf '%-6s %s %s  %s' "$tid" "$mark" "$title" "$CD$url$C0")")
  done < <(jqr "$TABS_JQ" <<<"$API_BODY")
}

tabs_menu() {
  local bid=$1 start=0 c n
  while :; do
    busy "Loading tabs$S_ELL"
    if ! tab_rows "$bid"; then msg err "$API_ERROR"; return; fi
    n=${#TAB_IDS[@]}
    local -a ids=("${TAB_IDS[@]}") items=("${TAB_ITEMS[@]}")
    items+=("$CG+ Open a new tab$C0" "$S_REF Refresh")
    MENU_START=$start
    menu "Tabs $S_SEP $bid" "$n tab(s) $S_SEP $S_DOT = active tab" "${items[@]}" || return
    c=$MENU_INDEX
    start=$c
    if (( c < n )); then
      tab_menu "$bid" "${ids[c]}"
    elif (( c == n )); then
      open_tab_flow "$bid"
    fi
  done
}

pick_tab() { # BID [TITLE] -> PICKED_TAB
  busy "Loading tabs$S_ELL"
  if ! tab_rows "$1"; then msg err "$API_ERROR"; return 1; fi
  if (( ${#TAB_IDS[@]} == 0 )); then msg err "No tabs are open."; return 1; fi
  local -a ids=("${TAB_IDS[@]}")
  menu "${2:-Pick a tab}" "$S_DOT = active tab" "${TAB_ITEMS[@]}" || return 1
  PICKED_TAB=${ids[MENU_INDEX]}
}

open_tab_flow() { # BID [COOKIE_STORE_ID]
  local bid=$1 csid=${2-} url body tid
  screen "Open a URL in $bid" "${csid:+Container: $csid}"
  ask_req url "URL" "" "example.org works too $S_SEP empty to cancel" || return
  url=$(normalize_url "$url")
  body=$(jq -nc --arg u "$url" --arg c "$csid" '{url: $u, waitUntil: "load", timeoutMs: 45000} + (if $c != "" then {cookieStoreId: $c} else {} end)')
  busy "Opening $url$S_ELL"
  if ! api POST "/v1/browsers/$bid/tabs" "$body"; then msg err "$API_ERROR"; return; fi
  tid=$(jq -r '.tab.tabId' <<<"$API_BODY")
  tab_menu "$bid" "$tid"
}

tab_menu() {
  local bid=$1 tid=$2 start=0 act title url
  local -a acts=("Navigate to a URL" "Reload" "Back" "Forward" "Bring to front"
    "Screenshot (visible area)" "Screenshot (full page)" "Read the page text" "Read the text of an element"
    "Get the HTML" "Find elements (CSS / XPath)" "Click an element" "Type into an element" "Press a key"
    "Scroll" "Wait for an element" "Run JavaScript in the page" "Close this tab")
  while :; do
    busy "Loading tab $tid$S_ELL"
    if ! api GET "/v1/browsers/$bid/tabs/$tid"; then msg err "Tab $tid is not available: $API_ERROR"; return; fi
    title=$(jq -r '.tab.title // ""' <<<"$API_BODY")
    url=$(jq -r '.tab.url // ""' <<<"$API_BODY")
    MENU_START=$start
    menu "Tab $tid $S_SEP ${title:-(untitled)}" "$url" "${acts[@]}" || return
    start=$MENU_INDEX
    act=${acts[MENU_INDEX]}
    case $act in
      "Navigate to a URL") tab_navigate "$bid" "$tid" "$url" ;;
      "Reload") ext_call "$bid" tabs.reload "[$tid]" && sleep 0.8 ;;
      "Back") ext_call "$bid" tabs.goBack "[$tid]" && sleep 0.8 ;;
      "Forward") ext_call "$bid" tabs.goForward "[$tid]" && sleep 0.8 ;;
      "Bring to front") ext_call "$bid" tabs.update "[$tid, {\"active\": true}]" && msg ok "Tab $tid is now the active tab." ;;
      "Screenshot (visible area)") tab_screenshot "$bid" "$tid" 0 ;;
      "Screenshot (full page)") tab_screenshot "$bid" "$tid" 1 ;;
      "Read the page text") tab_text "$bid" "$tid" "" ;;
      "Read the text of an element")
        local sel
        screen "Read the text of an element"
        ask_req sel "Selector" "" "CSS (e.g. main h1) or XPath (xpath=//h1) $S_SEP empty to cancel" && tab_text "$bid" "$tid" "$sel" ;;
      "Get the HTML") tab_html "$bid" "$tid" ;;
      "Find elements"*) tab_query "$bid" "$tid" ;;
      "Click an element") tab_click "$bid" "$tid" ;;
      "Type into an element") tab_type "$bid" "$tid" ;;
      "Press a key") tab_press "$bid" "$tid" ;;
      "Scroll") tab_scroll "$bid" "$tid" ;;
      "Wait for an element") tab_wait "$bid" "$tid" ;;
      "Run JavaScript in the page") tab_exec "$bid" "$tid" ;;
      "Close this tab")
        if confirm "Close tab $tid?" no "${title:-$url}"; then
          busy "Closing$S_ELL"
          if api DELETE "/v1/browsers/$bid/tabs/$tid"; then return; fi
          msg err "$API_ERROR"
        fi ;;
    esac
  done
}

tab_navigate() { # BID TID CURRENT_URL
  local url
  screen "Navigate tab $2"
  ask_req url "URL" "$3" "empty to cancel" || return
  url=$(normalize_url "$url")
  busy "Loading $url$S_ELL"
  if ! api POST "/v1/browsers/$1/tabs/$2/navigate" "$(jq -nc --arg u "$url" '{url: $u, timeoutMs: 45000}')"; then
    msg err "$API_ERROR"
  fi
}

tab_screenshot() { # BID TID FULL
  local fmt file ext
  choose fmt "Screenshot format" "" "png" "jpeg" || return
  ext=png
  [[ $fmt == jpeg ]] && ext=jpg
  screen "Save the screenshot"
  ask_save file "Save to" "$FOXTROT_DOWNLOADS/foxtrot-$1-tab$2-$(date +%Y%m%d-%H%M%S).$ext" || return
  busy "Capturing$S_ELL"
  if api_download "/v1/browsers/$1/tabs/$2/screenshot?format=$fmt&fullPage=$3" "$file"; then
    after_save "$file"
  else
    msg err "$API_ERROR"
  fi
}
