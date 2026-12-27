#!/bin/bash
# Push a file to the device: base64 streamed in chunks over telnet, md5-verified.
#   push-file.sh <local> <remote> [host]
set -euo pipefail
LOCAL="$1"; REMOTE="$2"; HOST="${3:-192.168.0.1}"
SD="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
MD5=$(md5sum "$LOCAL" | awk '{print $1}')

# wrap at 76 cols and split on line boundaries (telnet pty ~4096-byte line limit)
base64 -w76 "$LOCAL" > "$WORK/all.b64"
split -C 48000 "$WORK/all.b64" "$WORK/c."
n=$(ls "$WORK"/c.* | wc -l)
echo "push: $(stat -c%s "$LOCAL") bytes -> $REMOTE in $n chunks"

node "$SD/telnet-run.js" "$HOST" -c "rm -f /tmp/push.b64" >/dev/null 2>&1
i=0
for f in "$WORK"/c.*; do
  i=$((i+1))
  { echo "cat >> /tmp/push.b64 <<'WGCHUNK'"; cat "$f"; echo; echo "WGCHUNK"; echo "echo CHUNK_$i OK"; } > "$WORK/s"
  node "$SD/telnet-run.js" "$HOST" "$WORK/s" 2>&1 | grep -q "CHUNK_$i OK" || { echo "chunk $i failed"; exit 1; }
done

{ echo "base64 -d /tmp/push.b64 > '$REMOTE' && rm -f /tmp/push.b64"; echo "md5sum '$REMOTE' | awk '{print \$1}'"; } > "$WORK/fin"
out=$(node "$SD/telnet-run.js" "$HOST" "$WORK/fin" 2>&1 | sed 's/\r$//')
if echo "$out" | grep -q "$MD5"; then echo "push: OK ($MD5)"; else echo "push: MD5 MISMATCH"; echo "$out"; exit 1; fi
