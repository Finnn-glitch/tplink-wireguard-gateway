#!/bin/sh
# Boot entrypoint: load modules, bring the tunnel up if it was left enabled.
DIR=$(cd "$(dirname "$0")" && pwd)
. "$DIR/scripts/wg-lib.sh"

load_modules

if [ "$(get_setting enabled 0)" = "1" ] && [ -f "$CONF" ]; then
  log "re-enabling tunnel (was on)"
  sh "$DIR/scripts/wg-up.sh"
fi
