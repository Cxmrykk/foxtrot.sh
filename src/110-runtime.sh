# shellcheck shell=bash
# -----------------------------------------------------------------------------
#  Runtime checks and setup
# -----------------------------------------------------------------------------
if [[ -z ${BASH_VERSINFO-} ]] || (( BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 2) )); then
  echo "foxtrot: bash 4.2 or newer is required" >&2
  exit 1
fi
shopt -s extglob

for _dep in curl jq; do
  if ! command -v "$_dep" >/dev/null 2>&1; then
    echo "foxtrot: '$_dep' is required (for example: sudo apt install $_dep)" >&2
    exit 1
  fi
done
unset _dep

SCRIPT_PATH=$(readlink -f -- "${BASH_SOURCE[0]}" 2>/dev/null || printf '%s' "$0")

WORK=$(mktemp -d "${TMPDIR:-/tmp}/foxtrot.XXXXXXXX") || { echo "foxtrot: cannot create a temp dir" >&2; exit 1; }
chmod 700 "$WORK"

TUI=0
MENU_START=0
MENU_INDEX=0
MENU_ITEM=""
KEY=""
KEYCHAR=""
API_STATUS=""
API_BODY=""
API_ERROR=""
ROWS=24
COLS=80
CTX_BID=""
CTX_TID=""
CTX_WORLD=""
PICKED_TAB=""
PICKED_STORE=""
PICKED_STORE_NAME=""

cleanup() {
  if (( TUI )); then
    printf '\e[?7h\e[?25h\e[?1049l'
    stty echo icanon </dev/tty 2>/dev/null
  fi
  rm -rf -- "$WORK"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

if [[ $(locale charmap 2>/dev/null) == "UTF-8" ]]; then
  S_PTR='❯' S_DOT='●' S_OK='✔' S_ERR='✖' S_UP='▲' S_DN='▼' S_SEP='·' S_ELL='…' S_REF='↻' S_LOGO='◆' S_ARR='↑↓'
else
  S_PTR='>' S_DOT='*' S_OK='OK' S_ERR='X' S_UP='^' S_DN='v' S_SEP='-' S_ELL='...' S_REF='~' S_LOGO='#' S_ARR='Up/Down'
fi

set_colors() {
  if [[ -t 1 && ${TERM-} != dumb && -z ${NO_COLOR-} ]]; then
    C0=$'\e[0m' CB=$'\e[1m' CD=$'\e[2m' CR=$'\e[31m' CG=$'\e[32m' CY=$'\e[33m' CC=$'\e[36m'
  else
    C0='' CB='' CD='' CR='' CG='' CY='' CC=''
  fi
}

set_base() {
  FOXTROT_URL=${FOXTROT_URL%/}
  BASE_HOST=${FOXTROT_URL#*://}
  BASE_HOST=${BASE_HOST%%/*}
  BASE_HOST=${BASE_HOST##*@}
  BASE_HOST=${BASE_HOST%:*}
  HEADER="  $CB$CC$S_LOGO foxtrot$C0  $CD$BASE_HOST$C0"
}

write_headers() {
  printf 'Authorization: Bearer %s\n' "$FOXTROT_APP_TOKEN" >"$WORK/app.hdr"
  printf 'Authorization: Bearer %s\n' "$FOXTROT_ADMIN_TOKEN" >"$WORK/admin.hdr"
  chmod 600 "$WORK/app.hdr" "$WORK/admin.hdr"
}
