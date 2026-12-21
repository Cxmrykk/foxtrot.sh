# shellcheck shell=bash
# -----------------------------------------------------------------------------
#  Terminal UI prompts: text, secrets, numbers, files, JSON, code
# -----------------------------------------------------------------------------
ask() { # VAR LABEL [DEFAULT] [HINT]
  local __var=$1 __label=$2 __def=${3-} __hint=${4-} __val
  printf '\n  %s%s%s\n' "$CB" "$__label" "$C0"
  [[ -n $__hint ]] && printf '  %s%s%s\n' "$CD" "$__hint" "$C0"
  printf '\e[?25h'
  if ! IFS= read -r -e -i "$__def" -p "  $S_PTR " __val </dev/tty; then
    printf '\e[?25l\n'
    return 1
  fi
  printf '\e[?25l'
  printf -v "$__var" '%s' "$__val"
}

ask_req() { ask "$@" || return 1; [[ -n ${!1} ]]; }

ask_secret() { # VAR LABEL [HINT]
  local __v
  printf '\n  %s%s%s\n' "$CB" "$2" "$C0"
  [[ -n ${3-} ]] && printf '  %s%s%s\n' "$CD" "$3" "$C0"
  printf '  %s ' "$S_PTR"
  printf '\e[?25h'
  if ! IFS= read -r -s __v </dev/tty; then printf '\e[?25l\n'; return 1; fi
  printf '\e[?25l'
  [[ -n $__v ]] && printf '%s(%d characters)%s' "$CD" "${#__v}" "$C0"
  printf '\n'
  printf -v "$1" '%s' "$__v"
}

ask_int() { # VAR LABEL [DEFAULT] [HINT]   (empty allowed)
  local __v
  while :; do
    ask __v "$2" "${3-}" "${4-}" || return 1
    if [[ -z $__v ]]; then printf -v "$1" ''; return 0; fi
    if [[ $__v =~ ^-?[0-9]+$ ]]; then printf -v "$1" '%s' "$__v"; return 0; fi
    printf '  %s%s Please enter a whole number.%s\n' "$CR" "$S_ERR" "$C0"
  done
}

ask_file() { # VAR LABEL
  local __p
  while :; do
    ask __p "$2" "" "Tab completes paths $S_SEP empty to cancel" || return 1
    [[ -z $__p ]] && return 1
    __p=$(expand_path "$__p")
    [[ -f $__p && -r $__p ]] && break
    printf '  %s%s Not a readable file: %s%s\n' "$CR" "$S_ERR" "$__p" "$C0"
  done
  printf -v "$1" '%s' "$__p"
}

ask_save() { # VAR LABEL DEFAULT_PATH
  local __p
  ask __p "$2" "$3" "Tab completes paths $S_SEP empty to cancel" || return 1
  [[ -z $__p ]] && return 1
  __p=$(expand_path "$__p")
  [[ -d $__p ]] && __p="${__p%/}/${3##*/}"
  if ! mkdir -p -- "$(dirname -- "$__p")" 2>/dev/null; then msg err "Cannot create the folder for $__p"; return 1; fi
  if [[ -e $__p ]] && ! confirm "$__p already exists. Overwrite it?" no; then return 1; fi
  printf -v "$1" '%s' "$__p"
}

edit_text() { # VAR [INITIAL] [EXT]
  local __f="$WORK/edit-$RANDOM.${3:-txt}" __ed
  if ! __ed=$(editor_cmd); then msg err "No text editor found. Set \$EDITOR (for example: export EDITOR=nano)."; return 1; fi
  printf '%s' "${2-}" >"$__f"
  tui_suspend
  $__ed "$__f"
  tui_resume
  printf -v "$1" '%s' "$(<"$__f")"
}

ask_json() { # VAR LABEL [DEFAULT]
  local __v
  while :; do
    ask __v "$2" "${3-}" "JSON $S_SEP type e and press Enter to use an editor $S_SEP empty to cancel" || return 1
    [[ -z ${__v//[[:space:]]/} ]] && return 1
    if [[ $__v == e ]]; then edit_text __v "${3-}" json || return 1; fi
    if [[ -n ${__v//[[:space:]]/} ]] && jq empty <<<"$__v" >/dev/null 2>&1; then
      printf -v "$1" '%s' "$(jq -c . <<<"$__v")"
      return 0
    fi
    printf '  %s%s That is not valid JSON.%s\n' "$CR" "$S_ERR" "$C0"
  done
}

get_code() { # VAR TITLE [TEMPLATE] [EXT] [LINE_LABEL]
  local __c="" __f __ed
  __ed=$(editor_cmd) || __ed="none found"
  menu "$2" "How would you like to enter it?" "Write it in an editor ($__ed)" "Type a single line" "Load it from a file" || return 1
  case $MENU_INDEX in
    0) edit_text __c "${3-}" "${4:-js}" || return 1 ;;
    1) screen "$2"
       ask __c "${5:-JavaScript (a function body; use return to send back a value)}" "" "e.g. return document.title" || return 1 ;;
    2) screen "$2"
       ask_file __f "Path to the file" || return 1
       __c=$(<"$__f") ;;
  esac
  if [[ -z ${__c//[[:space:]]/} ]]; then msg err "Nothing was entered."; return 1; fi
  printf -v "$1" '%s' "$__c"
}
