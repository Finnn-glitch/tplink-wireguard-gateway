#!/bin/bash
# Pull a device file to a local path via base64 over telnet (exact bytes).
#   pull-file.sh <remote> <local> [host]
set -euo pipefail
REMOTE="$1"; LOCAL="$2"; HOST="${3:-192.168.0.1}"
SD="$(cd "$(dirname "$0")" && pwd)"
node "$SD/telnet-run.js" "$HOST" -c "echo __B64S__; base64 '$REMOTE'; echo __B64E__" 2>&1 \
  | sed 's/\r$//' \
  | awk '/__B64S__/{f=1;next} /__B64E__/{f=0} f' \
  | tr -d ' \t' \
  | base64 -d > "$LOCAL"
echo "pulled $REMOTE -> $LOCAL ($(stat -c%s "$LOCAL") bytes)"
