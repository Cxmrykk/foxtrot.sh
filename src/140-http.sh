# shellcheck shell=bash
# -----------------------------------------------------------------------------
#  HTTP
# -----------------------------------------------------------------------------
_api_finish() { # CURL_RC
  local rc=$1
  API_BODY=$(cat -- "$WORK/resp" 2>/dev/null)
  API_ERROR=""
  if (( rc != 0 )); then
    API_STATUS=000
    API_ERROR="Could not reach $FOXTROT_URL: $(tr -d '\r' <"$WORK/err" | sed 's/^curl: ([0-9]*) //' | head -n1)"
    return 1
  fi
  [[ $API_STATUS == 2* ]] && return 0
  API_ERROR=$(jq -r 'if type == "object" and .error then "\(.error): \(.detail // "")" else empty end' <<<"$API_BODY" 2>/dev/null)
  [[ -z $API_ERROR ]] && API_ERROR="HTTP $API_STATUS"
  [[ $API_STATUS == 401 ]] && API_ERROR+=" (check the token)"
  return 1
}

api() { # METHOD PATH [JSON_BODY] [app|admin|none]
  local method=$1 path=$2 body=${3-} auth=${4:-app}
  local -a args=(-sS -X "$method" -o "$WORK/resp" -w '%{http_code}' --max-time "$FOXTROT_TIMEOUT" -H 'Accept: application/json')
  case $auth in
    app) args+=(-H "@$WORK/app.hdr") ;;
    admin) args+=(-H "@$WORK/admin.hdr") ;;
  esac
  if [[ -n $body ]]; then
    printf '%s' "$body" >"$WORK/req"
    args+=(-H 'Content-Type: application/json' --data-binary "@$WORK/req")
  fi
  : >"$WORK/resp"
  API_STATUS=$(curl "${args[@]}" "$FOXTROT_URL$path" 2>"$WORK/err")
  _api_finish $?
}

api_upload() { # PATH FILE MIME
  : >"$WORK/resp"
  API_STATUS=$(curl -sS -X POST -o "$WORK/resp" -w '%{http_code}' --max-time "$FOXTROT_TIMEOUT" \
    -H "@$WORK/app.hdr" -H "Content-Type: $3" --data-binary "@$2" "$FOXTROT_URL$1" 2>"$WORK/err")
  _api_finish $?
}

api_download() { # PATH OUTFILE
  local tmp="$WORK/download" rc
  rm -f -- "$tmp"
  API_STATUS=$(curl -sS -o "$tmp" -w '%{http_code}' --max-time "$FOXTROT_TIMEOUT" -H "@$WORK/app.hdr" "$FOXTROT_URL$1" 2>"$WORK/err")
  rc=$?
  if (( rc == 0 )) && [[ $API_STATUS == 2* ]]; then
    if mv -f -- "$tmp" "$2"; then return 0; fi
    API_ERROR="could not write $2"
    return 1
  fi
  cp -f -- "$tmp" "$WORK/resp" 2>/dev/null || : >"$WORK/resp"
  rm -f -- "$tmp"
  _api_finish "$rc"
  return 1
}

rpc() { # BID ENVELOPE_JSON  (fails on error replies)
  api POST "/v1/browsers/$1/rpc" "$(jq -c '. + {v: 2, id: (.id // "foxtrot-cli")}' <<<"$2")" || return 1
  if [[ $(jq -r '.type' <<<"$API_BODY") == error ]]; then
    API_ERROR=$(jq -r '"\(.error): \(.detail // "")"' <<<"$API_BODY")
    return 1
  fi
}

ext_call() { # BID API ARGS_JSON
  if rpc "$1" "$(jq -nc --arg a "$2" --argjson x "$3" '{type: "ext.call", api: $a, args: $x}')"; then return 0; fi
  msg err "$API_ERROR"
  return 1
}
