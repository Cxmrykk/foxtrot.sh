# shellcheck shell=bash
# -----------------------------------------------------------------------------
#  Extension JS, raw RPC, capabilities
# -----------------------------------------------------------------------------
send_ext_eval() {
  if rpc "$CTX_BID" "$(jq -nc --arg c "$1" '{type: "ext.eval", code: $c, timeoutMs: 60000}')"; then
    jq -C '.result' <<<"$API_BODY"
  else
    printf '%s%s%s\n' "$CR" "$API_ERROR" "$C0"
  fi
}

ext_eval_flow() { # BID
  local code
  get_code code "JavaScript in the extension background" $'// Runs in the agent add-on background page.\n// `browser` is the full WebExtension API, `args` is null.\nconst tabs = await browser.tabs.query({});\nreturn tabs.map((t) => ({ id: t.id, url: t.url }));\n' || return
  CTX_BID=$1
  run_loop "Extension result" send_ext_eval "$code" js
}

send_raw() {
  local env
  if ! env=$(jq -ce 'if type == "object" and (.type | type) == "string" then . + {v: 2, id: (.id // "foxtrot-cli")} else error("not an envelope") end' <<<"$1" 2>/dev/null); then
    printf '%sThat is not a JSON object with a string "type".%s\n' "$CR" "$C0"
    return
  fi
  if api POST "/v1/browsers/$CTX_BID/rpc" "$env"; then
    jq -C . <<<"$API_BODY"
  else
    printf '%s%s%s\n' "$CR" "$API_ERROR" "$C0"
  fi
}

raw_rpc_flow() { # BID
  local env
  get_code env "Raw command for $1" $'{\n  "type": "tab.list"\n}\n' json "Envelope JSON, e.g. {\"type\":\"tab.list\"}" || return
  CTX_BID=$1
  run_loop "Reply from $1" send_raw "$env" json
}

capabilities_screen() { # BID
  local out
  busy "Loading capabilities$S_ELL"
  if ! api GET "/v1/browsers/$1/capabilities"; then msg err "$API_ERROR"; return; fi
  out=$(jq -r '
    "Agent \(.agent) $ protocol \(.protocol)",
    "Browser: \(.browser.name // "?") \(.browser.version // "") \(.browser.vendor // "")",
    "Modules loaded: \(if (.modules | length) > 0 then (.modules | join(", ")) else "none" end)",
    "",
    "\(.api.methods | length) API methods:",
    (.api.methods[] | "  browser.\(.)"),
    "",
    "\(.api.events | length) events:",
    (.api.events[] | "  browser.\(.)")' <<<"$API_BODY" | sed "s/ \\$ / $S_SEP /")
  show_text "Capabilities of $1" "$out"
}
