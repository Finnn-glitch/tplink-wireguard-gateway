#!/bin/sh
# Bring up the WireGuard tunnel (mode chosen from AllowedIPs: 0.0.0.0/0=full, subnet=split).
DIR=$(cd "$(dirname "$0")" && pwd)
. "$DIR/wg-lib.sh"

[ -f "$CONF" ] || { log "no config at $CONF"; exit 1; }
load_modules || exit 1

ADDR=$(conf_get Address)
[ -n "$ADDR" ] || { log "config missing Address"; exit 1; }
KILL=$(get_setting killswitch 0)
V4ONLY=$(get_setting ipv4_only 1)   # force IPv4 endpoint + blackhole IPv6

WGCONF="$STATE_DIR/wg0.wgconf"
make_wgconf "$WGCONF"

# capture the real WAN default route BEFORE creating wg0
set -- $(wan_route); WAN_GW="$1"; WAN_DEV="$2"
EP=$(conf_get Endpoint); EP_HOST=${EP%:*}; EP_PORT=${EP##*:}
echo "$WAN_GW" > "$STATE_DIR/wan_gw"; echo "$WAN_DEV" > "$STATE_DIR/wan_dev"

# (re)create interface
ip link del "$IFACE" 2>/dev/null
ip link add "$IFACE" type wireguard || { log "cannot create $IFACE (module loaded?)"; exit 1; }
"$WG_BIN" setconf "$IFACE" "$WGCONF" || { log "wg setconf failed"; ip link del "$IFACE" 2>/dev/null; exit 1; }

# address(es) — Address may be comma-separated (v4,v6)
echo "$ADDR" | tr ',' '\n' | while read a; do
  a=$(echo "$a" | sed 's/[[:space:]]//g'); [ -n "$a" ] && ip addr add "$a" dev "$IFACE" 2>/dev/null
done
MTU=$(conf_get MTU); ip link set "$IFACE" mtu "${MTU:-1420}"
ip link set "$IFACE" up

# when ipv4_only is on, force the endpoint to its IPv4 (A) address
APPLIED_V4=0
if [ "$V4ONLY" = 1 ]; then
  case "$EP_HOST" in
    \[*) ;;  # literal IPv6 endpoint, cannot force IPv4
    *) V4=$(ping -c1 -W2 "$EP_HOST" 2>/dev/null | sed -n 's/.*(\([0-9.]*\)).*/\1/p' | head -1)
       PEER=$("$WG_BIN" show "$IFACE" peers | head -1)
       if [ -n "$V4" ] && [ -n "$PEER" ]; then
         "$WG_BIN" set "$IFACE" peer "$PEER" endpoint "$V4:$EP_PORT"; APPLIED_V4=1
       else
         log "ipv4_only set but endpoint $EP_HOST has no IPv4 (A) record; keeping IPv6"
       fi ;;
  esac
fi
# the endpoint wg actually uses now
EP_IP=$("$WG_BIN" show "$IFACE" endpoints 2>/dev/null | head -1 | awk '{print $2}' | sed 's/:[0-9]*$//; s/^\[//; s/\]$//')
echo "$EP_IP" > "$STATE_DIR/ep_ip"

# routing mode from AllowedIPs: 0.0.0.0/0 -> full, otherwise -> split
AIPS=$(conf_get AllowedIPs)
FULL=0
echo "$AIPS" | tr ',' '\n' | grep -qE '^[[:space:]]*0\.0\.0\.0/0[[:space:]]*$' && FULL=1

# common firewall: NAT clients out wg0 + allow forwarding + MSS clamp
echo 1 > /proc/sys/net/ipv4/ip_forward
iptables -t nat -D POSTROUTING -o "$IFACE" -j MASQUERADE 2>/dev/null
iptables -t nat -A POSTROUTING -o "$IFACE" -j MASQUERADE
iptables -D FORWARD -i "$LAN_IF" -o "$IFACE" -j ACCEPT 2>/dev/null
iptables -I FORWARD 1 -i "$LAN_IF" -o "$IFACE" -j ACCEPT
iptables -D FORWARD -i "$IFACE" -o "$LAN_IF" -m state --state RELATED,ESTABLISHED -j ACCEPT 2>/dev/null
iptables -I FORWARD 2 -i "$IFACE" -o "$LAN_IF" -m state --state RELATED,ESTABLISHED -j ACCEPT
iptables -t mangle -D FORWARD -o "$IFACE" -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu 2>/dev/null
iptables -t mangle -A FORWARD -o "$IFACE" -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu
iptables -D FORWARD -i "$LAN_IF" ! -o "$IFACE" -j DROP 2>/dev/null   # clear any stale kill-switch

if [ "$FULL" = 1 ]; then
  # pin the endpoint to the real WAN
  case "$EP_IP" in
    *.*.*.*)
      if [ -n "$WAN_DEV" ] && [ "$WAN_DEV" != "$IFACE" ]; then
        if [ -n "$WAN_GW" ]; then ip route replace "$EP_IP/32" via "$WAN_GW" dev "$WAN_DEV" 2>/dev/null
        else ip route replace "$EP_IP/32" dev "$WAN_DEV" 2>/dev/null; fi
      fi ;;
  esac
  ip route replace 0.0.0.0/1 dev "$IFACE" 2>/dev/null
  ip route replace 128.0.0.0/1 dev "$IFACE" 2>/dev/null
  [ "$V4ONLY" = 1 ] && ip -6 route replace blackhole default metric 1 2>/dev/null
  [ "$KILL" = "1" ] && { iptables -A FORWARD -i "$LAN_IF" ! -o "$IFACE" -j DROP; log "kill-switch ON"; }
  MODE=full
else
  # route only the config's subnets via wg0; leave the default on WAN
  for p in $(echo "$AIPS" | tr ',' ' '); do
    p=$(echo "$p" | tr -d '[:space:]'); [ -z "$p" ] && continue
    case "$p" in
      0.0.0.0/0|::/0) ;;
      *:*) ip -6 route replace "$p" dev "$IFACE" 2>/dev/null ;;
      *)   ip route replace "$p" dev "$IFACE" 2>/dev/null ;;
    esac
  done
  # ensure no stale full-tunnel overrides remain from a previous run
  ip route del 0.0.0.0/1 dev "$IFACE" 2>/dev/null
  ip route del 128.0.0.0/1 dev "$IFACE" 2>/dev/null
  ip -6 route del blackhole default metric 1 2>/dev/null
  MODE=split
fi

# kick off a handshake immediately (wg is lazy) and keep it fresh
PEER=$("$WG_BIN" show "$IFACE" peers | head -1)
[ -n "$PEER" ] && "$WG_BIN" set "$IFACE" peer "$PEER" persistent-keepalive 25
# probe the subnet gateway (full tunnel: a public IP) to trigger the handshake
PROBE=1.1.1.1
if [ "$FULL" != 1 ]; then
  PROBE=""
  for p in $(echo "$AIPS" | tr ',' ' '); do
    p=$(echo "$p" | tr -d '[:space:]'); [ -z "$p" ] && continue
    case "$p" in *:*) continue ;; esac            # skip IPv6 entries
    ip4=${p%/*}
    case "$ip4" in *.0) PROBE="${ip4%.*}.1" ;; *) PROBE="$ip4" ;; esac
    break
  done
fi
[ -n "$PROBE" ] && (ping -c 2 -W 2 "$PROBE" >/dev/null 2>&1 &)

set_setting enabled 1
# physical-display VPN indicator
sh "$DIR/indicator.sh" start >/dev/null 2>&1
log "wg0 up ($MODE tunnel; allowedips='$AIPS' endpoint=$EP_IP via $WAN_DEV ipv4only=$V4ONLY)"
