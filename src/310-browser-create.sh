# shellcheck shell=bash
# -----------------------------------------------------------------------------
#  Browsers: the "New browser" form
# -----------------------------------------------------------------------------
create_browser() { # [PROFILE]
  local profile=${1-} size=1280x800 vnc=off vncpw="" dialogs=native rfp=default idle="" prefs="" proxy="" proxy_desc=none
  local sel=0 v c i bid body exts ok vnc_desc ext_desc idle_desc def
  local ptype phost pport puser ppass pbypass
  local -a xpis=() items=() popts=() pnames=() blob_ids=()
  while :; do
    case $vnc in
      off) vnc_desc="off" ;;
      app) vnc_desc="on, with the application's password" ;;
      own) vnc_desc="on, with its own password" ;;
    esac
    ext_desc="none"
    (( ${#xpis[@]} )) && ext_desc="${#xpis[@]} file(s): ${xpis[*]##*/}"
    if [[ -n $idle ]]; then idle_desc="after ${idle}s without a session"; else idle_desc="never"; fi
    items=(
      "$(printf '%-26s %s' 'Profile' "${profile:-ephemeral (fresh, deleted with the browser)}")"
      "$(printf '%-26s %s' 'Screen size' "$size")"
      "$(printf '%-26s %s' 'Live viewer (VNC)' "$vnc_desc")"
      "$(printf '%-26s %s' 'JavaScript dialogs' "$dialogs")"
      "$(printf '%-26s %s' 'Proxy' "$proxy_desc")"
      "$(printf '%-26s %s' 'Resist fingerprinting' "$rfp")"
      "$(printf '%-26s %s' 'Auto-stop when idle' "$idle_desc")"
      "$(printf '%-26s %s' 'Extra about:config prefs' "${prefs:-none}")"
      "$(printf '%-26s %s' 'Extensions (.xpi)' "$ext_desc")"
      "$CG$S_OK Create the browser$C0"
      "Cancel"
    )
    MENU_START=$sel
    menu "New browser" "Pick a setting and press Enter to change it, then choose \"Create the browser\"" "${items[@]}" || return 1
    sel=$MENU_INDEX
    case $sel in
      0)
        busy "Loading profiles$S_ELL"
        if ! api GET /v1/profiles; then msg err "$API_ERROR"; continue; fi
        mapfile -t pnames < <(jq -r '.profiles[] | select(.inUse | not) | .name' <<<"$API_BODY")
        popts=("Ephemeral (a fresh profile, deleted with the browser)")
        for v in "${pnames[@]}"; do popts+=("Profile: $v"); done
        popts+=("$CG+ New persistent profile$S_ELL$C0")
        menu "Profile" "Persistent profiles keep cookies and logins; profiles in use are hidden" "${popts[@]}" || continue
        c=$MENU_INDEX
        if (( c == 0 )); then
          profile=""
        elif (( c == ${#popts[@]} - 1 )); then
          screen "New persistent profile"
          ask v "Profile name" "" "lowercase letters, digits, - and _ (created together with the browser) $S_SEP empty to cancel" || continue
          [[ -z $v ]] && continue
          if valid_name "$v"; then profile=$v; else msg err "Profile names must match ^[a-z0-9][a-z0-9_-]{0,62}\$"; fi
        else
          profile=${pnames[c-1]}
        fi ;;
      1)
        choose v "Screen size" "Current: $size" 1280x800 1366x768 1440x900 1536x864 1600x900 1920x1080 2560x1440 3840x2160 "Custom$S_ELL" || continue
        if [[ $v == Custom* ]]; then
          screen "Custom screen size"
          ask v "Width x height" "$size" "between 320x240 and 7680x4320, e.g. 1024x768" || continue
        fi
        if [[ $v =~ ^([0-9]+)x([0-9]+)$ ]] && (( BASH_REMATCH[1] >= 320 && BASH_REMATCH[1] <= 7680 && BASH_REMATCH[2] >= 240 && BASH_REMATCH[2] <= 4320 )); then
          size=$v
        else
          msg err "Use WIDTHxHEIGHT between 320x240 and 7680x4320."
        fi ;;
      2)
        choose v "Live viewer (VNC)" "Watch and control the browser from your web browser" "Off" "On, with the application's VNC password" "On, with a password of its own" || continue
        case $v in
          Off) vnc=off ;;
          *application*) vnc=app ;;
          *)
            screen "VNC password for this browser"
            ask_secret v "Password" "6-64 printable characters, no spaces $S_SEP empty to cancel" || continue
            [[ -z $v ]] && continue
            if valid_vnc_pw "$v"; then vncpw=$v vnc=own; else msg err "VNC passwords are 6-64 printable ASCII characters without spaces."; fi ;;
        esac ;;
      3)
        choose v "JavaScript dialogs (alert / confirm / prompt)" "" "native (shown like in a normal browser)" "accept (confirm returns true, prompt its default)" "dismiss (confirm returns false, prompt null)" || continue
        dialogs=${v%% *} ;;
      4)
        choose v "Proxy" "Current: $proxy_desc" "None" "HTTP / HTTPS proxy" "SOCKS5 proxy" "SOCKS4 proxy" || continue
        if [[ $v == None ]]; then proxy="" proxy_desc=none; continue; fi
        case $v in HTTP*) ptype=http ;; SOCKS5*) ptype=socks5 ;; *) ptype=socks4 ;; esac
        screen "$v"
        ask_req phost "Proxy host" "" "e.g. proxy.example.com $S_SEP empty to cancel" || continue
        ask_int pport "Proxy port" "" "1-65535" || continue
        if [[ -z $pport ]] || (( pport < 1 || pport > 65535 )); then msg err "The port must be between 1 and 65535."; continue; fi
        ask puser "Username (optional)" "" "empty for none" || continue
        ppass=""
        if [[ -n $puser ]]; then ask_secret ppass "Proxy password" || continue; fi
        ask pbypass "Hosts that skip the proxy (optional)" "localhost, 127.0.0.1" "comma separated" || continue
        proxy=$(PU=$puser PP=$ppass jq -nc --arg t "$ptype" --arg h "$phost" --argjson p "$pport" --arg b "$pbypass" \
          '{type: $t, host: $h, port: $p, bypass: ($b | split(",") | map(gsub("^\\s+|\\s+$"; "")) | map(select(. != "")))}
           + (if env.PU != "" then {username: env.PU, password: env.PP} else {} end)')
        proxy_desc="$ptype://$phost:$pport${puser:+ (user $puser)}" ;;
      5)
        choose v "Resist fingerprinting" "privacy.resistFingerprinting" "default (LibreWolf's own setting)" "on" "off" || continue
        rfp=${v%% *} ;;
      6)
        screen "Auto-stop when idle"
        ask v "Seconds without any WebSocket session before the browser stops" "$idle" "empty = never" || continue
        if [[ -z $v || $v =~ ^[0-9]+$ ]]; then idle=$v; else msg err "Enter a whole number of seconds."; fi ;;
      7)
        screen "Extra about:config prefs" "Example: {\"browser.startup.homepage\": \"https://example.org\", \"media.autoplay.default\": 0}"
        def=$prefs
        [[ -z $def ]] && def='{}'
        ask_json v "Prefs as a JSON object" "$def" || continue
        if jq -e 'type == "object" and all(.[]; type == "boolean" or type == "number" or type == "string")' <<<"$v" >/dev/null 2>&1; then
          if [[ $v == '{}' ]]; then prefs=""; else prefs=$v; fi
        else
          msg err "Prefs must be an object whose values are booleans, integers or strings."
        fi ;;
      8)
        choose v "Extensions" "$ext_desc" "Add an .xpi file" "Remove all" || continue
        if [[ $v == Add* ]]; then
          screen "Add an extension"
          ask_file v "Path to the .xpi file" && xpis+=("$v")
        else
          xpis=()
        fi ;;
      9)
        ok=1 bid="" blob_ids=()
        for i in "${xpis[@]}"; do
          busy "Uploading ${i##*/}$S_ELL"
          if api_upload /v1/blobs "$i" application/x-xpinstall; then
            blob_ids+=("$(jq -r '.blob.id' <<<"$API_BODY")")
          else
            msg err "Uploading ${i##*/} failed: $API_ERROR"
            ok=0
            break
          fi
        done
        if (( ok )); then
          exts=$(printf '%s\n' "${blob_ids[@]}" | jq -R . | jq -sc 'map(select(. != "") | {blob: .})')
          body=$(VNCPW=$vncpw jq -nc --arg size "$size" --arg profile "$profile" --arg dialogs "$dialogs" --arg vnc "$vnc" \
            --arg rfp "$rfp" --arg idle "$idle" --argjson proxy "${proxy:-null}" --argjson prefs "${prefs:-null}" --argjson exts "$exts" '
            {screen: $size, dialogs: $dialogs}
            + (if $profile != "" then {profile: $profile} else {} end)
            + (if $vnc == "app" then {vnc: true} elif $vnc == "own" then {vnc: {password: env.VNCPW}} else {} end)
            + (if $proxy != null then {proxy: $proxy} else {} end)
            + (if $prefs != null then {prefs: $prefs} else {} end)
            + (if $rfp == "on" then {resistFingerprinting: true} elif $rfp == "off" then {resistFingerprinting: false} else {} end)
            + (if $idle != "" then {idleTimeoutS: ($idle | tonumber)} else {} end)
            + (if ($exts | length) > 0 then {extensions: $exts} else {} end)')
          busy "Creating the browser$S_ELL"
          if api POST /v1/browsers "$body"; then
            bid=$(jq -r '.browser.id' <<<"$API_BODY")
          else
            ok=0
            msg err "$API_ERROR"
          fi
        fi
        for i in "${blob_ids[@]}"; do api DELETE "/v1/blobs/$i" >/dev/null; done
        (( ok )) || continue
        if confirm "Browser $bid created. Wait until it is ready?" yes "It usually takes a few seconds."; then
          if wait_ready "$bid" && [[ $vnc != off ]] && confirm "Open the live viewer now?" yes; then
            vnc_open "$bid"
          fi
        fi
        browser_menu "$bid"
        return 0 ;;
      10) return 1 ;;
    esac
  done
}
