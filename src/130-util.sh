# shellcheck shell=bash
# -----------------------------------------------------------------------------
#  Small utilities
# -----------------------------------------------------------------------------
urlencode() { jq -rn --arg v "$1" '$v | @uri'; }

qs() { # key value key value ... -> ?k=v&k=v (empty values skipped)
  local out=""
  while (( $# >= 2 )); do
    [[ -n $2 ]] && out+="&$1=$(urlencode "$2")"
    shift 2
  done
  [[ -n $out ]] && printf '?%s' "${out:1}"
  return 0
}

mask() {
  if (( ${#1} > 10 )); then printf '%s%s%s' "${1:0:4}" "$S_ELL" "${1: -4}"; else printf '****'; fi
}

is_placeholder() { [[ -z $1 || $1 == PASTE_* ]]; }

valid_name() { local LC_ALL=C; [[ $1 =~ ^[a-z0-9][a-z0-9_-]{0,62}$ ]]; }
valid_module_name() { local LC_ALL=C; [[ $1 =~ ^[A-Za-z0-9_.-]{1,64}$ ]]; }
valid_vnc_pw() { local LC_ALL=C; [[ $1 =~ ^[!-~]{6,64}$ ]]; }
valid_key() { local LC_ALL=C; [[ $1 =~ ^[A-Za-z0-9_]+(\+[A-Za-z0-9_]+)*$ ]]; }

normalize_url() {
  local u=$1
  if [[ $u != *://* && ! $u =~ ^(about|data|javascript|view-source|blob): ]]; then u="https://$u"; fi
  printf '%s' "$u"
}

expand_path() {
  local p=$1
  if [[ $p == "~" || $p == "~/"* ]]; then p=$HOME${p:1}; fi
  printf '%s' "$p"
}

table() {
  if command -v column >/dev/null 2>&1; then column -t -s $'\t'; else tr '\t' ' '; fi
}

clip() {
  if [[ -n ${WAYLAND_DISPLAY-} ]] && command -v wl-copy >/dev/null 2>&1; then
    printf '%s' "$1" | wl-copy
  elif [[ -n ${DISPLAY-} ]] && command -v xclip >/dev/null 2>&1; then
    printf '%s' "$1" | xclip -selection clipboard
  elif [[ -n ${DISPLAY-} ]] && command -v xsel >/dev/null 2>&1; then
    printf '%s' "$1" | xsel --clipboard --input
  elif command -v base64 >/dev/null 2>&1 && [[ -w /dev/tty ]]; then
    printf '\e]52;c;%s\a' "$(printf '%s' "$1" | base64 | tr -d '\n')" >/dev/tty   # OSC 52, works over SSH in most terminals
  else
    return 1
  fi
}

open_url() {
  command -v xdg-open >/dev/null 2>&1 || return 1
  [[ -n ${DISPLAY-}${WAYLAND_DISPLAY-} ]] || return 1
  (xdg-open "$1" >/dev/null 2>&1 &)
}

editor_cmd() {
  local e=${VISUAL:-${EDITOR:-}}
  if [[ -z $e ]]; then
    for e in nano vim vi; do command -v "$e" >/dev/null 2>&1 && break; e=""; done
  fi
  [[ -n $e ]] && printf '%s' "$e"
}

ext_for_mime() {
  case $1 in
    image/png) echo png ;; image/jpeg) echo jpg ;; image/gif) echo gif ;; image/webp) echo webp ;;
    text/plain*) echo txt ;; text/html*) echo html ;; application/json*) echo json ;;
    application/pdf) echo pdf ;; application/zip) echo zip ;; application/x-xpinstall) echo xpi ;;
    *) echo bin ;;
  esac
}

save_to_script() { # NAME VALUE
  local name=$1 val=$2
  if [[ ! -w $SCRIPT_PATH ]]; then msg err "Cannot write to $SCRIPT_PATH"; return 1; fi
  if [[ ! $val =~ ^[A-Za-z0-9._~:/@%+=,-]*$ ]]; then msg err "This value contains characters that cannot be saved into the script safely."; return 1; fi
  if ! grep -q "^$name=" "$SCRIPT_PATH"; then msg err "$name is not defined in $SCRIPT_PATH"; return 1; fi
  sed -i "s|^$name=.*|$name=\"\${$name:-$val}\"|" "$SCRIPT_PATH" || { msg err "Could not update $SCRIPT_PATH"; return 1; }
  return 0
}
