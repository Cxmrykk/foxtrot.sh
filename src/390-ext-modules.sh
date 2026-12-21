# shellcheck shell=bash
# -----------------------------------------------------------------------------
#  Modules (runtime add-on logic inside the browser)
# -----------------------------------------------------------------------------
modules_menu() {
  local bid=$1 c n v kind h
  local -a names hands items
  while :; do
    busy "Loading modules$S_ELL"
    if ! api GET "/v1/browsers/$bid/modules"; then msg err "$API_ERROR"; return; fi
    names=() hands=() items=()
    while IFS=$'\t' read -r v kind h; do
      names+=("$v"); hands+=("$h")
      items+=("$(printf '%-24s %-11s handlers: %s' "$v" "$kind" "$h")")
    done < <(jqr '.modules[] | [.name, (if .persist then "persistent" else "temporary" end), (.handlers | if length == 0 then "-" else join(", ") end)] | @tsv' <<<"$API_BODY")
    n=${#names[@]}
    items+=("$CG+ Load a module$C0")
    menu "Modules $S_SEP $bid" "Your own add-on logic, loaded at runtime" "${items[@]}" || return
    c=$MENU_INDEX
    if (( c == n )); then
      module_load "$bid"
      continue
    fi
    menu "Module ${names[c]}" "handlers: ${hands[c]}" "Call a handler" "Unload it" || continue
    case $MENU_INDEX in
      0) module_call "$bid" "${names[c]}" "${hands[c]}" ;;
      1) if confirm "Unload module ${names[c]}?" no; then
           busy "Unloading$S_ELL"
           if api DELETE "/v1/browsers/$bid/modules/${names[c]}"; then msg ok "Module unloaded."; else msg err "$API_ERROR"; fi
         fi ;;
    esac
  done
}

module_call() { # BID NAME HANDLERS
  local bid=$1 name=$2 method data
  local -a hl=()
  [[ $3 != - ]] && IFS=',' read -ra hl <<<"${3//, /,}"
  if (( ${#hl[@]} )); then
    choose method "Call a handler of $name" "" "${hl[@]}" "Other$S_ELL" || return
  else
    method="Other"
  fi
  if [[ $method == Other* ]]; then
    screen "Call a handler of $name"
    ask_req method "Handler name" "" "empty to cancel" || return
  fi
  screen "Call $name.$method"
  ask_json data "Data to pass (JSON)" "null" || return
  busy "Calling $name.$method$S_ELL"
  if api POST "/v1/browsers/$bid/modules/$name/call" "$(jq -nc --arg m "$method" --argjson d "$data" '{method: $m, data: $d, timeoutMs: 60000}')"; then
    show_text "Result of $name.$method" "$(jq -C '.result' <<<"$API_BODY")"
  else
    msg err "$API_ERROR"
  fi
}

module_load() { # BID
  local how name code config body file p=0
  choose how "Load a module" "" "Write the background code" "Load a full module definition (JSON file)" || return
  if [[ $how == Write* ]]; then
    screen "Load a module"
    ask_req name "Module name" "" "letters, digits, . _ - (an existing name is replaced) $S_SEP empty to cancel" || return
    if ! valid_module_name "$name"; then msg err "Module names must match [A-Za-z0-9_.-]{1,64}."; return; fi
    get_code code "Background code of $name" "$MODULE_TEMPLATE" || return
    screen "Load $name"
    ask_json config "Config passed as module.config (JSON)" "{}" || return
    confirm "Keep it loaded across browser restarts?" no && p=1
    body=$(jq -nc --arg n "$name" --arg c "$code" --argjson cfg "$config" --argjson p "$p" '{name: $n, background: $c, config: $cfg, persist: ($p == 1), timeoutMs: 60000}')
  else
    screen "Load a module definition" "JSON with name, background, contentScripts, config and persist"
    ask_file file "Path to the JSON file" || return
    if ! jq -e 'type == "object" and (.name | type) == "string"' "$file" >/dev/null 2>&1; then
      msg err "The file must be a JSON object with at least a \"name\"."
      return
    fi
    body=$(jq -c '. + {timeoutMs: 60000}' "$file")
  fi
  busy "Loading the module$S_ELL"
  if api POST "/v1/browsers/$1/modules" "$body"; then msg ok "Module $(jq -r '.module' <<<"$API_BODY") loaded."; else msg err "$API_ERROR"; fi
}
