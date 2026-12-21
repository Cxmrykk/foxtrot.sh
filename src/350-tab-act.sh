# shellcheck shell=bash
# -----------------------------------------------------------------------------
#  Tabs: click, type, press, scroll, wait, run page JavaScript
# -----------------------------------------------------------------------------
tab_click() { # BID TID
  local sel how body path
  screen "Click in tab $2"
  ask_req sel "Selector" "" "CSS (e.g. button[type=submit]) or XPath (xpath=//a[text()='Next']) $S_SEP empty to cancel" || return
  choose how "How should it be clicked?" "$sel" "Synthetic click (fast, isTrusted = false)" "Real mouse click (trusted, moves the pointer)" "Double click (synthetic)" "Right click (synthetic)" || return
  path="/v1/browsers/$1/tabs/$2/click"
  case $how in
    Synthetic*) body=$(jq -nc --arg s "$sel" '{selector: $s, timeoutMs: 15000}') ;;
    Real*) path="/v1/browsers/$1/input/click"; body=$(jq -nc --arg s "$sel" --argjson t "$2" '{tabId: $t, selector: $s, timeoutMs: 15000}') ;;
    Double*) body=$(jq -nc --arg s "$sel" '{selector: $s, count: 2, timeoutMs: 15000}') ;;
    Right*) body=$(jq -nc --arg s "$sel" '{selector: $s, button: "right", timeoutMs: 15000}') ;;
  esac
  busy "Clicking$S_ELL"
  if api POST "$path" "$body"; then msg ok "Clicked $sel."; else msg err "$API_ERROR"; fi
}

tab_type() { # BID TID
  local bid=$1 tid=$2 sel text how clear=0 enter=0 target
  screen "Type into tab $tid"
  ask_req sel "Selector of the field" "" "e.g. input[name=q] $S_SEP empty to cancel" || return
  ask text "Text to type" "" "" || return
  confirm "Clear the field first?" yes "$sel" && clear=1
  confirm "Press Enter afterwards?" no "$sel" && enter=1
  choose how "How should it be typed?" "" "Synthetic key events (fast)" "Real keyboard (trusted, slower)" || return
  busy "Typing$S_ELL"
  if [[ $how == Synthetic* ]]; then
    if ! api POST "/v1/browsers/$bid/tabs/$tid/type" "$(jq -nc --arg s "$sel" --arg t "$text" --argjson c "$clear" '{selector: $s, text: $t, clear: ($c == 1), timeoutMs: 15000}')"; then
      msg err "$API_ERROR"; return
    fi
    if (( enter )); then
      if ! api POST "/v1/browsers/$bid/tabs/$tid/press" "$(jq -nc --arg s "$sel" '{selector: $s, key: "Enter", timeoutMs: 15000}')"; then
        msg err "$API_ERROR"; return
      fi
    fi
  else
    target=$(jq -nc --argjson t "$tid" --arg s "$sel" '{tabId: $t, selector: $s, timeoutMs: 15000}')
    if (( clear )); then
      if ! api POST "/v1/browsers/$bid/input/click" "$target"; then msg err "$API_ERROR"; return; fi
      if ! api POST "/v1/browsers/$bid/input/key" '{"keys": ["ctrl+a", "BackSpace"]}'; then msg err "$API_ERROR"; return; fi
      if ! api POST "/v1/browsers/$bid/input/type" "$(jq -nc --arg t "$text" '{text: $t}')"; then msg err "$API_ERROR"; return; fi
    else
      if ! api POST "/v1/browsers/$bid/input/type" "$(jq -c --arg t "$text" '. + {text: $t}' <<<"$target")"; then msg err "$API_ERROR"; return; fi
    fi
    if (( enter )); then
      if ! api POST "/v1/browsers/$bid/input/key" '{"keys": ["Return"]}'; then msg err "$API_ERROR"; return; fi
    fi
  fi
  msg ok "Typed into $sel."
}

tab_press() { # BID TID
  local key mod sel body
  choose key "Press a key in tab $2" "Sent as synthetic keyboard events" Enter Tab Escape Backspace Delete Space ArrowUp ArrowDown ArrowLeft ArrowRight PageUp PageDown Home End "Other$S_ELL" || return
  if [[ $key == Other* ]]; then
    screen "Press a key"
    ask_req key "Key" "" "a single character (e.g. a) or a key name (e.g. F5) $S_SEP empty to cancel" || return
  fi
  [[ $key == Space ]] && key=' '
  choose mod "Hold a modifier?" "" "None" "Control" "Shift" "Alt" "Meta" || return
  screen "Press a key"
  ask sel "Element to focus first (optional)" "" "CSS / XPath selector $S_SEP empty = whatever has focus" || return
  body=$(jq -nc --arg k "$key" --arg m "$mod" --arg s "$sel" '{key: $k, timeoutMs: 15000} + (if $m != "None" then {modifiers: [$m]} else {} end) + (if $s != "" then {selector: $s} else {} end)')
  busy "Pressing$S_ELL"
  if api POST "/v1/browsers/$1/tabs/$2/press" "$body"; then msg ok "Key pressed."; else msg err "$API_ERROR"; fi
}

tab_scroll() { # BID TID
  local how sel body
  choose how "Scroll tab $2" "" "To the top" "To the bottom" "Down 600 px" "Up 600 px" "Bring an element into view" || return
  case $how in
    "To the top") body='{"to": "top"}' ;;
    "To the bottom") body='{"to": "bottom"}' ;;
    Down*) body='{"dy": 600}' ;;
    Up*) body='{"dy": -600}' ;;
    *)
      screen "Bring an element into view"
      ask_req sel "Selector" "" "empty to cancel" || return
      body=$(jq -nc --arg s "$sel" '{selector: $s, timeoutMs: 15000}') ;;
  esac
  busy "Scrolling$S_ELL"
  if api POST "/v1/browsers/$1/tabs/$2/scroll" "$body"; then
    msg ok "Scroll position: $(jq -r '"\(.x | floor), \(.y | floor)"' <<<"$API_BODY")"
  else
    msg err "$API_ERROR"
  fi
}

tab_wait() { # BID TID
  local sel state secs
  screen "Wait for an element in tab $2"
  ask_req sel "Selector" "" "CSS or xpath=$S_ELL $S_SEP empty to cancel" || return
  choose state "Wait until the element is$S_ELL" "$sel" visible attached hidden detached || return
  screen "Wait for $sel ($state)"
  ask_int secs "Give up after how many seconds?" "30" "1-110" || return
  [[ -z $secs ]] && secs=30
  if (( secs < 1 || secs > 110 )); then msg err "Choose between 1 and 110 seconds."; return; fi
  busy "Waiting up to ${secs}s for $sel to be $state$S_ELL"
  if api POST "/v1/browsers/$1/tabs/$2/wait_for" "$(jq -nc --arg s "$sel" --arg st "$state" --argjson t "$(( secs * 1000 ))" '{selector: $s, state: $st, timeoutMs: $t}')"; then
    msg ok "$sel is $state."
  else
    msg err "$API_ERROR"
  fi
}

send_tab_exec() {
  if api POST "/v1/browsers/$CTX_BID/tabs/$CTX_TID/exec" "$(jq -nc --arg c "$1" --arg w "$CTX_WORLD" '{code: $c, world: $w, timeoutMs: 60000}')"; then
    jq -C '.result' <<<"$API_BODY"
  else
    printf '%s%s%s\n' "$CR" "$API_ERROR" "$C0"
  fi
}

tab_exec() { # BID TID
  local world code
  choose world "Run JavaScript in tab $2" "Which JavaScript world?" "page (the site's own world: its variables and functions)" "content (isolated extension world: has foxtrotd.emit / foxtrotd.call)" || return
  world=${world%% *}
  get_code code "JavaScript for tab $2 ($world world)" $'// A function body: use `return` to send a value back. `await` works.\nreturn {\n  title: document.title,\n  links: document.links.length,\n};\n' || return
  CTX_BID=$1 CTX_TID=$2 CTX_WORLD=$world
  run_loop "Result from tab $2" send_tab_exec "$code" js
}
