# shellcheck shell=bash
# -----------------------------------------------------------------------------
#  Tabs: reading text, HTML and matching elements
# -----------------------------------------------------------------------------
tab_text() { # BID TID SELECTOR
  local body
  body=$(jq -nc --arg s "$3" '{timeoutMs: 15000} + (if $s != "" then {selector: $s} else {} end)')
  busy "Reading the text$S_ELL"
  if ! api POST "/v1/browsers/$1/tabs/$2/text" "$body"; then msg err "$API_ERROR"; return; fi
  text_actions "Text of tab $2${3:+ ($3)}" "$(jq -r '.text // ""' <<<"$API_BODY")" txt
}

tab_html() { # BID TID
  local which sel="" body
  choose which "Get the HTML of tab $2" "" "The whole page" "One element" || return
  if [[ $which == One* ]]; then
    screen "HTML of one element"
    ask_req sel "Selector" "" "CSS or xpath=$S_ELL $S_SEP empty to cancel" || return
  fi
  body=$(jq -nc --arg s "$sel" '{timeoutMs: 15000, outer: true} + (if $s != "" then {selector: $s} else {} end)')
  busy "Fetching the HTML$S_ELL"
  if ! api POST "/v1/browsers/$1/tabs/$2/html" "$body"; then msg err "$API_ERROR"; return; fi
  text_actions "HTML of tab $2${sel:+ ($sel)}" "$(jq -r '.html // ""' <<<"$API_BODY")" html
}

tab_query() { # BID TID
  local sel out
  screen "Find elements in tab $2"
  ask_req sel "Selector" "" "CSS (e.g. a.button, #login) or XPath (xpath=//h1) $S_SEP empty to cancel" || return
  busy "Searching$S_ELL"
  if ! api POST "/v1/browsers/$1/tabs/$2/query" "$(jq -nc --arg s "$sel" '{selector: $s, limit: 200}')"; then msg err "$API_ERROR"; return; fi
  out=$(jq -r '
    "\(.count) element(s) match" + (if .count > (.elements | length) then " (first \(.elements | length) shown)" else "" end) + "\n",
    (.elements | to_entries[] | .value as $el |
      "\(.key + 1). <\($el.tag)"
      + (if ($el.id // "") != "" then "#" + $el.id else "" end)
      + (if ($el.attrs.class // "") != "" then "." + ($el.attrs.class | split(" ") | map(select(. != "")) | join(".")) else "" end)
      + ">"
      + (if $el.visible then "" else "  [hidden]" end)
      + "  at \($el.rect.x | floor),\($el.rect.y | floor) size \($el.rect.width | floor)x\($el.rect.height | floor)"
      + (if ($el.text // "") != "" then "\n     " + ($el.text | gsub("\\s+"; " ") | .[0:140]) else "" end)
      + (if ($el.value // "") != "" then "\n     value: " + $el.value else "" end)
      + (if ($el.attrs.href // "") != "" then "\n     href: " + $el.attrs.href else "" end))' <<<"$API_BODY")
  show_text "Matches for $sel" "$out"
}
