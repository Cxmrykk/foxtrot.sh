# shellcheck shell=bash
# -----------------------------------------------------------------------------
#  jq helpers
# -----------------------------------------------------------------------------
JQ_DEFS='
def nz: if . == null or . == "" then "-" else tostring end;
def hs: if . < 1024 then "\(.) B"
  elif . < 1048576 then "\((. / 1024 * 10 | floor) / 10) KB"
  elif . < 1073741824 then "\((. / 1048576 * 10 | floor) / 10) MB"
  else "\((. / 1073741824 * 100 | floor) / 100) GB" end;
def day: if . == null then "-" else (floor | todate | .[0:16] | sub("T"; " ")) end;
'
TABS_JQ='.tabs | sort_by(.windowId, .index)[] | [(.tabId | tostring), (if .active then "*" else "-" end), ((.title // "") | if . == "" then "(untitled)" else . end), (.url | nz)] | @tsv'
COOKIE_IMPORT_JQ='.[] | select(type == "object" and .name != null and .domain != null) |
  {url: ((if .secure then "https" else "http" end) + "://" + (.domain | ltrimstr(".")) + (.path // "/")),
   name, value: (.value // ""), path: (.path // "/"), secure: (.secure // false), httpOnly: (.httpOnly // false)}
  + (if (.sameSite // "unspecified") != "unspecified" then {sameSite} else {} end)
  + (if .hostOnly == true then {} else {domain} end)
  + (if (.session // false) or .expirationDate == null then {} else {expirationDate} end)
  + (if (.firstPartyDomain // "") != "" then {firstPartyDomain} else {} end)'
MODULE_TEMPLATE='// Module background code.
// Available: browser (tracked WebExtension API), module, setTimeout, setInterval, ...
// module.handle(name, async (data, sender) => result) exposes a callable handler.
module.handle("ping", async (data) => ({ pong: data, at: Date.now() }));
module.log("loaded with config", module.config);
'

jqr() { jq -r "$JQ_DEFS$1" "${@:2}"; }
