# shellcheck shell=bash
# -----------------------------------------------------------------------------
#  Terminal UI views: long text, result actions, run loops, state badges
# -----------------------------------------------------------------------------
show_text() { # TITLE TEXT
  local title=$1 text=$2 lines prompt
  term_size
  lines=$(printf '%s\n' "$text" | wc -l)
  if (( lines > ROWS - 7 )) && command -v less >/dev/null 2>&1; then
    prompt=$(printf '%s' "$title (q to go back, arrows scroll, / searches)" | sed 's/[\\?:.%]/\\&/g')
    printf '\e[?7h\e[?25h'
    { printf '%s\n\n  %s%s%s\n\n' "$HEADER" "$CB" "$title" "$C0"; printf '%s\n' "$text"; } | less -R -P "$prompt"
    printf '\e[?1049h\e[?25l'
  else
    screen "$title"
    printf '\n'
    printf '%s\n' "$text" | sed 's/^/  /'
    pause
  fi
}

text_actions() { # TITLE TEXT [EXT]
  local title=$1 text=$2 ext=${3:-txt} file lines
  lines=$(( $(printf '%s' "$text" | wc -l) + 1 ))
  while :; do
    menu "$title" "$lines line(s), ${#text} characters" "View it" "Save it to a file" "Copy it to the clipboard" || return
    case $MENU_INDEX in
      0) show_text "$title" "$text" ;;
      1) screen "$title"
         ask_save file "Save to" "$FOXTROT_DOWNLOADS/foxtrot-$(date +%Y%m%d-%H%M%S).$ext" || continue
         if printf '%s\n' "$text" >"$file"; then msg ok "Saved to $file"; else msg err "Could not write $file"; fi ;;
      2) copy_msg "$text" ;;
    esac
  done
}

after_save() { # FILE
  local f=$1 size
  size=$(du -h -- "$f" 2>/dev/null | cut -f1)
  if command -v xdg-open >/dev/null 2>&1 && [[ -n ${DISPLAY-}${WAYLAND_DISPLAY-} ]]; then
    if menu "Saved" "$f ($size)" "Open it" "Done" && (( MENU_INDEX == 0 )); then open_url "$f"; fi
  else
    msg ok "Saved to $f ($size)"
  fi
}

run_loop() { # TITLE SENDER CODE [EXT]
  local title=$1 sender=$2 code=$3 ext=${4:-js} out
  while :; do
    busy "Running$S_ELL"
    out=$("$sender" "$code")
    show_text "$title" "$out"
    menu "$title" "What next?" "Run it again" "Edit and run again" "Done" || return
    case $MENU_INDEX in
      1) edit_text code "$code" "$ext" || return ;;
      2) return ;;
    esac
  done
}

state_fmt() {
  local col=$CD
  case $1 in
    ready) col=$CG ;;
    starting | restarting) col=$CY ;;
    crashed) col=$CR ;;
  esac
  printf '%s%s%s %-10s' "$col" "$S_DOT" "$C0" "$1"
}
