# shellcheck shell=bash
# -----------------------------------------------------------------------------
#  Entry point
# -----------------------------------------------------------------------------
main() {
  set_colors
  set_base
  write_headers
  if (( $# )); then
    if [[ -z $FOXTROT_URL && ! $1 =~ ^(help|-h|--help)$ ]]; then
      echo "foxtrot: no server is configured; set FOXTROT_URL, or run '$0' once to save one" >&2
      exit 1
    fi
    cli "$@"
    exit $?
  fi
  if [[ ! -t 0 || ! -t 1 ]]; then
    echo "foxtrot: the interactive menu needs a terminal; see '$0 help'" >&2
    exit 1
  fi
  tui_enter
  first_run
  main_menu
}

main "$@"
