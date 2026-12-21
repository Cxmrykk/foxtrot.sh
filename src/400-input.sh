# shellcheck shell=bash
# -----------------------------------------------------------------------------
#  Trusted input (real X11 mouse and keyboard)
# -----------------------------------------------------------------------------
input_send() { # BID ACTION BODY
  busy "Sending input$S_ELL"
  if api POST "/v1/browsers/$1/input/$2" "$3"; then
    msg ok "Done.$(jq -r 'if .screenX != null then " Pointer at \(.screenX), \(.screenY) on the screen." elif .scaleX != null then " Offset \(.offsetX | floor), \(.offsetY | floor), scale \(.scaleX), \(.scaleY)." else "" end' <<<"$API_BODY")"
  else
    msg err "$API_ERROR"
  fi
}

input_menu() {
  local bid=$1 act sel sel2 text keys x y b cnt dy body
  local -a acts=("Click an element" "Click at page coordinates" "Click at screen coordinates" "Hover over an element"
    "Type text into an element" "Type text where the focus is" "Press keys" "Scroll the mouse wheel"
    "Drag an element onto another" "Calibrate a tab")
  local -a keylist
  while :; do
    menu "Trusted input $S_SEP $bid" "Real X11 mouse and keyboard events (isTrusted = true)" "${acts[@]}" || return
    act=${acts[MENU_INDEX]}
    case $act in
      "Click an element")
        pick_tab "$bid" "Click in which tab?" || continue
        screen "Click an element"
        ask_req sel "Selector" "" "empty to cancel" || continue
        choose b "Mouse button" "" left right middle || continue
        choose cnt "Clicks" "" "1" "2" "3" || continue
        input_send "$bid" click "$(jq -nc --argjson t "$PICKED_TAB" --arg s "$sel" --arg b "$b" --argjson c "$cnt" '{tabId: $t, selector: $s, button: $b, count: $c, timeoutMs: 15000}')" ;;
      "Click at page coordinates")
        pick_tab "$bid" "Click in which tab?" || continue
        screen "Click at page coordinates" "Viewport pixels from the top-left corner of the page"
        ask_int x "X" "" "" || continue
        ask_int y "Y" "" "" || continue
        [[ -z $x || -z $y ]] && continue
        input_send "$bid" click "$(jq -nc --argjson t "$PICKED_TAB" --argjson x "$x" --argjson y "$y" '{tabId: $t, x: $x, y: $y}')" ;;
      "Click at screen coordinates")
        screen "Click at screen coordinates" "X11 screen pixels"
        ask_int x "Screen X" "" "" || continue
        ask_int y "Screen Y" "" "" || continue
        [[ -z $x || -z $y ]] && continue
        input_send "$bid" click "$(jq -nc --argjson x "$x" --argjson y "$y" '{screenX: $x, screenY: $y}')" ;;
      "Hover over an element")
        pick_tab "$bid" "Hover in which tab?" || continue
        screen "Hover over an element"
        ask_req sel "Selector" "" "empty to cancel" || continue
        input_send "$bid" move "$(jq -nc --argjson t "$PICKED_TAB" --arg s "$sel" '{tabId: $t, selector: $s, timeoutMs: 15000}')" ;;
      "Type text into an element")
        pick_tab "$bid" "Type in which tab?" || continue
        screen "Type text into an element" "The element is clicked first to focus it"
        ask_req sel "Selector" "" "empty to cancel" || continue
        ask text "Text" "" "" || continue
        input_send "$bid" type "$(jq -nc --argjson t "$PICKED_TAB" --arg s "$sel" --arg x "$text" '{tabId: $t, selector: $s, text: $x, timeoutMs: 15000}')" ;;
      "Type text where the focus is")
        screen "Type text where the focus is"
        ask_req text "Text" "" "empty to cancel" || continue
        input_send "$bid" type "$(jq -nc --arg x "$text" '{text: $x}')" ;;
      "Press keys")
        screen "Press keys" "xdotool key names, separated by spaces"
        ask_req keys "Keys" "" "e.g. Return $S_SEP ctrl+a BackSpace $S_SEP ctrl+shift+t $S_SEP Tab Tab Return $S_SEP F5" || continue
        read -ra keylist <<<"$keys"
        for x in "${keylist[@]}"; do
          if ! valid_key "$x"; then msg err "\"$x\" is not a valid key name (letters, digits, _ joined with +)."; continue 2; fi
        done
        input_send "$bid" key "$(printf '%s\n' "${keylist[@]}" | jq -R . | jq -sc '{keys: .}')" ;;
      "Scroll the mouse wheel")
        screen "Scroll the mouse wheel"
        ask_int dy "Notches (positive = down, negative = up)" "5" "-200 to 200" || continue
        [[ -z $dy ]] && continue
        if (( dy < -200 || dy > 200 )); then msg err "Use -200 to 200 notches."; continue; fi
        ask sel "Scroll over an element (optional)" "" "selector $S_SEP empty = wherever the pointer is" || continue
        if [[ -n $sel ]]; then
          pick_tab "$bid" "Which tab is the element in?" || continue
          body=$(jq -nc --argjson t "$PICKED_TAB" --arg s "$sel" --argjson d "$dy" '{tabId: $t, selector: $s, dy: $d, timeoutMs: 15000}')
        else
          body=$(jq -nc --argjson d "$dy" '{dy: $d}')
        fi
        input_send "$bid" scroll "$body" ;;
      "Drag an element onto another")
        pick_tab "$bid" "Drag in which tab?" || continue
        screen "Drag and drop"
        ask_req sel "Drag this element" "" "selector $S_SEP empty to cancel" || continue
        ask_req sel2 "Drop it on this element" "" "selector $S_SEP empty to cancel" || continue
        input_send "$bid" drag "$(jq -nc --argjson t "$PICKED_TAB" --arg a "$sel" --arg b "$sel2" '{tabId: $t, from: {selector: $a}, to: {selector: $b}}')" ;;
      "Calibrate a tab")
        pick_tab "$bid" "Calibrate which tab?" || continue
        input_send "$bid" calibrate "$(jq -nc --argjson t "$PICKED_TAB" '{tabId: $t}')" ;;
    esac
  done
}
