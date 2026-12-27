#!/bin/sh
# Physical-display "VPN" indicator
DIR=$(cd "$(dirname "$0")" && pwd)
. "$DIR/wg-lib.sh"

WGIND="$WG_DIR/bin/wgind"
FLAG=/tmp/wg-portal/vpn-on
PIDF=/tmp/wg-portal/indicator.pid
X=40; Y=5
INTERVAL=2

case "${1:-}" in
start)
  [ -x "$WGIND" ] || { echo "indicator: $WGIND missing"; exit 0; }
  # stop any previous loop
  [ -f "$PIDF" ] && kill "$(cat "$PIDF" 2>/dev/null)" 2>/dev/null
  touch "$FLAG"
  ( while [ -e "$FLAG" ]; do "$WGIND" draw "$X" "$Y" >/dev/null 2>&1; sleep "$INTERVAL"; done ) &
  echo $! > "$PIDF"
  echo "indicator: started (pid $(cat "$PIDF"))"
  ;;
stop)
  rm -f "$FLAG"
  [ -f "$PIDF" ] && { kill "$(cat "$PIDF" 2>/dev/null)" 2>/dev/null; rm -f "$PIDF"; }
  kill $(pidof wgind) 2>/dev/null
  # full redraw to erase the badge
  /etc/init.d/start_oledd restart >/dev/null 2>&1
  echo "indicator: stopped"
  ;;
*)
  echo "usage: indicator.sh start|stop"; exit 1;;
esac
