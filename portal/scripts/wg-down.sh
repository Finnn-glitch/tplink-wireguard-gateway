#!/bin/sh
# Tear down the WireGuard gateway and restore normal routing.
DIR=$(cd "$(dirname "$0")" && pwd)
. "$DIR/wg-lib.sh"

EP_IP=$(cat "$STATE_DIR/ep_ip" 2>/dev/null)

# remove firewall rules
iptables -t nat -D POSTROUTING -o "$IFACE" -j MASQUERADE 2>/dev/null
iptables -D FORWARD -i "$LAN_IF" -o "$IFACE" -j ACCEPT 2>/dev/null
iptables -D FORWARD -i "$IFACE" -o "$LAN_IF" -m state --state RELATED,ESTABLISHED -j ACCEPT 2>/dev/null
iptables -t mangle -D FORWARD -o "$IFACE" -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu 2>/dev/null
iptables -D FORWARD -i "$LAN_IF" ! -o "$IFACE" -j DROP 2>/dev/null

# remove routes
ip route del 0.0.0.0/1 dev "$IFACE" 2>/dev/null
ip route del 128.0.0.0/1 dev "$IFACE" 2>/dev/null
ip -6 route del blackhole default metric 1 2>/dev/null
[ -n "$EP_IP" ] && ip route del "$EP_IP/32" 2>/dev/null

# drop the interface
ip link del "$IFACE" 2>/dev/null

# stop physical-display VPN indicator
sh "$DIR/indicator.sh" stop >/dev/null 2>&1

set_setting enabled 0
log "wg0 down, normal routing restored"
