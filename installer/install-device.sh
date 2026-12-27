#!/bin/bash
# Root -> push portal+modules+wg to /data -> persist -> start -> verify.
#   install-device.sh <ip> <artifacts_dir>
set -euo pipefail
HOST="${1:-192.168.0.1}"
ART="${2:-}"                     # dir with the modules + wg + wgind
SCRIPTS_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$SCRIPTS_DIR/.."
PORTAL="$ROOT/portal"
DEST=/data/wg-portal
[ -n "$ART" ] || ART="$ROOT/prebuilt"

for f in udp_tunnel.ko ip6_udp_tunnel.ko wireguard.ko wg wgind; do
  [ -f "$ART/$f" ] || { echo "ERROR: missing artifact $ART/$f"; exit 1; }
done

echo "### 1. ensure root shell on $HOST"
node "$SCRIPTS_DIR/root-device.js" "$HOST"

echo "### 2. package portal + modules + wg"
STAGE="$(mktemp -d)"; TAR="$STAGE.tar.gz"
cp -a "$PORTAL/." "$STAGE/"
mkdir -p "$STAGE/modules" "$STAGE/bin"
cp "$ART/udp_tunnel.ko" "$ART/ip6_udp_tunnel.ko" "$ART/wireguard.ko" "$STAGE/modules/"
cp "$ART/wg" "$STAGE/bin/wg"
cp "$ART/wgind" "$STAGE/bin/wgind"
find "$STAGE" -type f \( -name '*.sh' -o -name 'api' \) -exec sed -i 's/\r$//' {} +
tar czf "$TAR" -C "$STAGE" .
MD5=$(md5sum "$TAR" | awk '{print $1}')
echo "    package $(stat -c%s "$TAR") bytes md5=$MD5"

echo "### 3. push to $DEST (chunked), persist, start"
node "$SCRIPTS_DIR/telnet-run.js" "$HOST" -c "mkdir -p $DEST /tmp/wg-portal" >/dev/null 2>&1
bash "$SCRIPTS_DIR/push-file.sh" "$TAR" /tmp/wgp.tgz "$HOST"

TMP="$(mktemp)"
{
  echo "cd $DEST && tar xzf /tmp/wgp.tgz && rm -f /tmp/wgp.tgz && echo EXTRACT_OK || echo EXTRACT_FAIL"
  echo "chmod -R 755 $DEST 2>/dev/null; true"
  echo "sh $DEST/scripts/persist.sh install"
  echo "sh $DEST/start.sh"
  echo "echo '--- modules ---'; lsmod | grep -q wireguard && echo 'wireguard loaded' || echo 'MODULES NOT LOADED'"
  echo "echo '--- persist ---'; sh $DEST/scripts/persist.sh status"
} > "$TMP"
node "$SCRIPTS_DIR/telnet-run.js" "$HOST" "$TMP" 2>&1 | sed 's/\r$//'
rm -f "$TMP" "$TAR"; rm -rf "$STAGE"
echo "### backend installed on $HOST (UI is added by admin-integrate.sh)"
