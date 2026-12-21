# shellcheck shell=bash
# -----------------------------------------------------------------------------
#  Terminal UI primitives: screen control, keys, messages, menus
# -----------------------------------------------------------------------------
tui_suspend() { printf '\e[?7h\e[?25h\e[?1049l'; }
tui_resume() { printf '\e[?1049h\e[?25l'; }
tui_enter() { TUI=1; tui_resume; }

term_size() {
  local s
  s=$(stty size </dev/tty 2>/dev/null) || s="24 80"
  ROWS=${s% *} COLS=${s#* }
  [[ $ROWS =~ ^[0-9]+$ ]] || ROWS=24
  [[ $COLS =~ ^[0-9]+$ ]] || COLS=80
}

read_key() {
  local k="" s=""
  KEY="" KEYCHAR=""
  if ! IFS= read -rsn1 k </dev/tty; then exit 1; fi
  if [[ $k == $'\e' ]]; then
    while IFS= read -rsn1 -t 0.05 s </dev/tty; do
      k+=$s
      if (( ${#k} == 2 )) && [[ $s != '[' && $s != 'O' ]]; then break; fi
      if (( ${#k} > 2 )) && [[ $s == [A-Za-z~] ]]; then break; fi
    done
  fi
  case $k in
    $'\e[A' | $'\eOA') KEY=up ;;
    $'\e[B' | $'\eOB') KEY=down ;;
    $'\e[C' | $'\eOC') KEY=right ;;
    $'\e[D' | $'\eOD') KEY=left ;;
    $'\e[5~') KEY=pgup ;;
    $'\e[6~') KEY=pgdn ;;
    $'\e[H' | $'\eOH' | $'\e[1~' | $'\e[7~') KEY=home ;;
    $'\e[F' | $'\eOF' | $'\e[4~' | $'\e[8~') KEY=end ;;
    $'\e') KEY=esc ;;
    '' | $'\n' | $'\r') KEY=enter ;;
    $'\x7f' | $'\b') KEY=backspace ;;
    $'\e'*) KEY=other ;;
    *) if [[ $k == [[:print:]] ]]; then KEY=char KEYCHAR=$k; else KEY=other; fi ;;
  esac
}

screen() { # TITLE [SUBTITLE]
  printf '\e[H\e[2J\e[?7h%s\n\n  %s%s%s\n' "$HEADER" "$CB" "$1" "$C0"
  [[ -n ${2-} ]] && printf '  %s%s%s\n' "$CD" "$2" "$C0"
  return 0
}

busy() { printf '\e[H\e[2J\e[?7h%s\n\n  %s%s%s\n' "$HEADER" "$CD" "${1:-Working$S_ELL}" "$C0"; }

pause() { printf '\n  %sPress any key to continue%s%s' "$CD" "$S_ELL" "$C0"; read_key; }

msg() { # ok|err|warn|info TEXT
  local kind=$1 icon col text
  shift
  case $kind in
    ok) icon=$S_OK col=$CG ;;
    err) icon=$S_ERR col=$CR ;;
    warn) icon='!' col=$CY ;;
    *) icon='i' col=$CC ;;
  esac
  text=$*
  printf '\n  %s%s%s %s\n' "$col" "$icon" "$C0" "${text//$'\n'/$'\n    '}"
  pause
}

copy_msg() {
  if clip "$1"; then msg ok "Copied to the clipboard."; else msg err "No clipboard tool found (install wl-clipboard, xclip or xsel)."; fi
}

# menu TITLE SUBTITLE ITEM...  -> MENU_INDEX / MENU_ITEM, returns 1 on Esc
menu() {
  local title=$1 sub=$2
  shift 2
  local -a items=("$@") plain=() view=()
  local sel=${MENU_START:-0} top=0 filter="" i idx n avail out esc=$'\e' p
  MENU_START=0
  for i in "${!items[@]}"; do
    p=${items[i]//${esc}\[*([0-9;])m/}
    plain[i]=${p,,}
  done
  while :; do
    view=()
    for i in "${!items[@]}"; do
      if [[ -z $filter || ${plain[i]} == *"${filter,,}"* ]]; then view+=("$i"); fi
    done
    n=${#view[@]}
    (( sel > n - 1 )) && sel=$(( n - 1 ))
    (( sel < 0 )) && sel=0
    term_size
    avail=$(( ROWS - 8 ))
    [[ -n $sub ]] && avail=$(( avail - 1 ))
    (( avail < 1 )) && avail=1
    (( sel < top )) && top=$sel
    (( sel >= top + avail )) && top=$(( sel - avail + 1 ))
    (( top > n - avail )) && top=$(( n - avail ))
    (( top < 0 )) && top=0

    out=$'\e[H\e[2J\e[?7l'"$HEADER"$'\n\n'"  $CB$title$C0"$'\n'
    [[ -n $sub ]] && out+="  $CD$sub$C0"$'\n'
    out+=$'\n'
    if (( top > 0 )); then out+="    $CD$S_UP more$C0"$'\n'; else out+=$'\n'; fi
    if (( n == 0 )); then out+="    ${CD}nothing matches \"$filter\"$C0"$'\n'; fi
    for (( i = top; i < n && i < top + avail; i++ )); do
      idx=${view[i]}
      if (( i == sel )); then
        out+="  $CC$S_PTR$C0 $CB${items[idx]//$C0/$C0$CB}$C0"$'\n'
      else
        out+="    ${items[idx]}"$'\n'
      fi
    done
    if (( top + avail < n )); then out+="    $CD$S_DN more$C0"$'\n'; else out+=$'\n'; fi
    out+=$'\n'
    [[ -n $filter ]] && out+="  ${CY}filter:$C0 $filter   "
    out+="$CD$S_ARR move  Enter select  type to filter  Esc back$C0"
    printf '%s' "$out"

    read_key
    case $KEY in
      up) (( n )) && sel=$(( (sel - 1 + n) % n )) ;;
      down) (( n )) && sel=$(( (sel + 1) % n )) ;;
      pgup) sel=$(( sel - avail )) ;;
      pgdn) sel=$(( sel + avail )) ;;
      home) sel=0 ;;
      end) sel=$(( n - 1 )) ;;
      enter | right)
        if (( n )); then
          MENU_INDEX=${view[sel]}
          MENU_ITEM=${items[MENU_INDEX]}
          printf '\e[?7h'
          return 0
        fi ;;
      esc | left)
        if [[ -n $filter ]]; then filter="" sel=0; else printf '\e[?7h'; return 1; fi ;;
      backspace) filter=${filter%?} sel=0 ;;
      char) filter+=$KEYCHAR sel=0 ;;
    esac
  done
}

choose() { # VAR TITLE SUBTITLE OPTION...
  local __var=$1 __t=$2 __s=$3
  shift 3
  menu "$__t" "$__s" "$@" || return 1
  printf -v "$__var" '%s' "${@:MENU_INDEX+1:1}"
}

confirm() { # QUESTION [yes|no] [SUBTITLE]
  if [[ ${2:-no} == yes ]]; then MENU_START=0; else MENU_START=1; fi
  menu "$1" "${3-}" "Yes" "No" || return 1
  (( MENU_INDEX == 0 ))
}
