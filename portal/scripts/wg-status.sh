#!/bin/sh
# Emit JSON status for the portal UI.
DIR=$(cd "$(dirname "$0")" && pwd)
. "$DIR/wg-lib.sh"

enabled=$(get_setting enabled 0)
killswitch=$(get_setting killswitch 0)
ipv4_only=$(get_setting ipv4_only 1)
modloaded=false; modules_loaded && modloaded=true
hascfg=false; [ -f "$CONF" ] && hascfg=true
up=false; ip link show "$IFACE" >/dev/null 2>&1 && up=true

endpoint=""; handshake=0; rx=0; tx=0; peer=""
if [ "$up" = true ]; then
  peer=$("$WG_BIN" show "$IFACE" peers 2>/dev/null | head -1)
  if [ -n "$peer" ]; then
    endpoint=$("$WG_BIN" show "$IFACE" endpoints 2>/dev/null | head -1 | awk '{print $2}')
    handshake=$("$WG_BIN" show "$IFACE" latest-handshakes 2>/dev/null | head -1 | awk '{print $2}')
    set -- $("$WG_BIN" show "$IFACE" transfer 2>/dev/null | head -1)
    rx=$2; tx=$3
  fi
fi
now=$(date +%s)
hs_ago=-1; [ -n "$handshake" ] && [ "$handshake" -gt 0 ] 2>/dev/null && hs_ago=$((now - handshake))

# connected = handshake within last 180s
connected=false
[ "$hs_ago" -ge 0 ] 2>/dev/null && [ "$hs_ago" -le 180 ] 2>/dev/null && connected=true

printf '{'
printf '"enabled":%s,' "$([ "$enabled" = 1 ] && echo true || echo false)"
printf '"up":%s,' "$up"
printf '"connected":%s,' "$connected"
printf '"modules_loaded":%s,' "$modloaded"
printf '"has_config":%s,' "$hascfg"
printf '"killswitch":%s,' "$([ "$killswitch" = 1 ] && echo true || echo false)"
printf '"ipv4_only":%s,' "$([ "$ipv4_only" = 1 ] && echo true || echo false)"
printf '"endpoint":"%s",' "${endpoint:-}"
printf '"handshake_seconds_ago":%s,' "${hs_ago:--1}"
printf '"rx_bytes":%s,' "${rx:-0}"
printf '"tx_bytes":%s' "${tx:-0}"
printf '}'
