# shellcheck shell=bash
# -----------------------------------------------------------------------------
#  Registered scripts
# -----------------------------------------------------------------------------
scripts_menu() {
  local bid=$1 c n sid world matches runat kind
  local -a ids kinds items
  while :; do
    busy "Loading scripts$S_ELL"
    if ! api GET "/v1/browsers/$bid/scripts"; then msg err "$API_ERROR"; return; fi
    ids=() kinds=() items=()
    while IFS=$'\t' read -r sid world matches runat kind; do
      ids+=("$sid"); kinds+=("$kind")
      items+=("$(printf '%-8s %-15s %-14s %s  %s' "$world" "$runat" "$kind" "$matches" "$CD$sid$C0")")
    done < <(jqr '.scripts[] | [.script, .world, (.matches | join(",")), .runAt, (if .module then "module:\(.module)" elif .persist then "persistent" else "temporary" end)] | @tsv' <<<"$API_BODY")
    n=${#ids[@]}
    items+=("$CG+ Register a new script$C0")
    menu "Registered scripts $S_SEP $bid" "$n script(s) $S_SEP they run automatically on matching pages" "${items[@]}" || return
    c=$MENU_INDEX
    if (( c == n )); then
      script_register "$bid"
      continue
    fi
    if [[ ${kinds[c]} == module:* ]]; then
      msg info "This script belongs to ${kinds[c]#module:}. Unload that module to remove it."
      continue
    fi
    if confirm "Unregister this script?" no "${ids[c]}"; then
      busy "Unregistering$S_ELL"
      if api DELETE "/v1/browsers/$bid/scripts/${ids[c]}"; then msg ok "Script unregistered."; else msg err "$API_ERROR"; fi
    fi
  done
}

script_register() { # BID
  local matches world runat af=0 ps=0 js body
  screen "Register a script"
  ask_req matches "URL match patterns" "<all_urls>" "comma separated, e.g. https://*.example.com/* $S_SEP empty to cancel" || return
  choose world "Which JavaScript world?" "" "content (isolated; gets foxtrotd.emit / foxtrotd.call)" "page (the site's own world)" || return
  world=${world%% *}
  choose runat "When should it run?" "" document_idle document_end document_start || return
  confirm "Run it in every frame (iframes too)?" no && af=1
  confirm "Keep it across browser restarts?" no "Otherwise it lasts until the browser restarts" && ps=1
  get_code js "Script code" $'// Runs on every matching page.\n// In the content world, `foxtrotd.emit(name, data)` sends an event to WebSocket clients.\nconsole.log("foxtrot script on", location.href);\n' || return
  body=$(jq -nc --arg m "$matches" --arg js "$js" --arg w "$world" --arg r "$runat" --argjson a "$af" --argjson p "$ps" \
    '{matches: ($m | split(",") | map(gsub("^\\s+|\\s+$"; "")) | map(select(. != ""))), js: $js, world: $w, runAt: $r, allFrames: ($a == 1), persist: ($p == 1)}')
  busy "Registering$S_ELL"
  if api POST "/v1/browsers/$1/scripts" "$body"; then msg ok "Script registered: $(jq -r '.script' <<<"$API_BODY")"; else msg err "$API_ERROR"; fi
}
