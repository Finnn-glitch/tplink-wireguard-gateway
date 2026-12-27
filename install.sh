#!/bin/bash
#   ./install.sh [--ip 192.168.0.1]
# Roots the device, copies the kernel modules + wg + backend to internal flash,
# and integrates a native WireGuard section into the TP-Link admin UI.
set -euo pipefail
cd "$(dirname "$0")"

IP=192.168.0.1
while [ $# -gt 0 ]; do
  case "$1" in
    --ip) IP="$2"; shift 2;;
    -h|--help) sed -n '2,6p' "$0"; exit 0;;
    *) echo "unknown arg: $1"; exit 1;;
  esac
done

command -v node >/dev/null 2>&1 || { echo "ERROR: Node.js is required."; exit 1; }
for f in udp_tunnel.ko ip6_udp_tunnel.ko wireguard.ko wg; do
  [ -f "prebuilt/$f" ] || { echo "ERROR: prebuilt/$f missing."; exit 1; }
done

./installer/install-device.sh "$IP" ./prebuilt
./installer/admin-integrate.sh "$IP"

cat <<EOF

 Done. Open the TP-Link admin UI at http://$IP and go to:
   Advanced -> WireGuard  (Status / Settings / Config)
EOF
