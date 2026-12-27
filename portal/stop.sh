#!/bin/sh
# Bring the tunnel down.
DIR=$(cd "$(dirname "$0")" && pwd)
. "$DIR/scripts/wg-lib.sh"
sh "$DIR/scripts/wg-down.sh" 2>/dev/null
set_setting enabled 0
log "tunnel stopped"
