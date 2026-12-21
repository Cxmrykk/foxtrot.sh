#!/usr/bin/env bash
# =============================================================================
#  foxtrot.sh  -  interactive terminal client for foxtrotd
#  Version: @VERSION@
#
#  Interactive:  ./foxtrot.sh
#                Arrow keys move, Enter selects, typing filters the list,
#                Esc (or Left) goes back, Ctrl+C quits.
#  Scriptable:   ./foxtrot.sh help
#
#  The server is read from FOXTROT_URL, or asked for on first run.
#
#  Required: bash 4.2+, curl 7.55+, jq 1.6+
#  Optional: less (long output), column (tables), xdg-open (viewer/files),
#            wl-copy / xclip / xsel (clipboard), file (MIME types), $EDITOR
#
#  Built from src/ by build.sh. Edit the modules, not this file.
# =============================================================================
