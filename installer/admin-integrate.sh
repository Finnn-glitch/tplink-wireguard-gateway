#!/bin/bash
# Add the native WireGuard category to the admin UI (menu, routes, templates,
# controller, help, CSS, root CGI). Idempotent; re-run after a firmware update.
#   admin-integrate.sh <ip>
set -euo pipefail
HOST="${1:-192.168.0.1}"
SD="$(cd "$(dirname "$0")" && pwd)"
ROOT="$SD/.."; ADMIN="$ROOT/admin"; WWW=/WEBSERVER/www
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT

echo "### 1. backup originals once (on device)"
node "$SD/telnet-run.js" "$HOST" -c "for f in settings.min.js settings.html i18n/str_en.properties; do [ -f $WWW/\$f ] && [ ! -f $WWW/\$f.wgorig ] && cp $WWW/\$f $WWW/\$f.wgorig; done; echo backup-ok" 2>&1 | grep -q backup-ok && echo "   ok"

echo "### 2. pull PRISTINE settings.min.js (.wgorig) so patching is idempotent"
bash "$SD/pull-file.sh" "$WWW/settings.min.js.wgorig" "$WORK/settings.min.js" "$HOST" >/dev/null
echo "   $(stat -c%s "$WORK/settings.min.js") bytes"

echo "### 3. patch menu + routes (WireGuard between Dial-up and Wireless)"
node "$ADMIN/patch-settings.js" "$WORK/settings.min.js"

echo "### 4. push patched settings.min.js + templates + controller"
bash "$SD/push-file.sh" "$WORK/settings.min.js" "$WWW/settings.min.js" "$HOST" | grep push:
for h in wireguardStatus wireguardSettings wireguardConfig; do
  bash "$SD/push-file.sh" "$ADMIN/advHTML/$h.html" "$WWW/advHTML/$h.html" "$HOST" | grep push:
done
bash "$SD/push-file.sh" "$ADMIN/wgadmin.js" "$WWW/wgadmin.js" "$HOST" | grep push:
bash "$SD/push-file.sh" "$ADMIN/wgadmin.css" "$WWW/wgadmin.css" "$HOST" | grep push:
for h in wireguardStatus wireguardSettings wireguardConfig; do
  bash "$SD/push-file.sh" "$ADMIN/helpHTML/${h}Help.html" "$WWW/helpHTML/${h}Help.html" "$HOST" | grep push:
done
# root backend CGI
bash "$SD/push-file.sh" "$ADMIN/cgi-bin/wg" "$WWW/cgi-bin/wg" "$HOST" | grep push:
node "$SD/telnet-run.js" "$HOST" -c "chmod 755 $WWW/cgi-bin/wg" >/dev/null 2>&1

echo "### 5. add <script> to settings.html + i18n labels (idempotent)"
node "$SD/telnet-run.js" "$HOST" -c '
W=/WEBSERVER/www
grep -q "wgadmin.js" $W/settings.html || sed -i "s#<script src=\"settings.min.js\"></script>#<script src=\"settings.min.js\"></script>\n    <script src=\"wgadmin.js\"></script>#" $W/settings.html
grep -q "wgadmin.css" $W/settings.html || sed -i "s#<link rel=\"stylesheet\" href=\"settings.css\">#<link rel=\"stylesheet\" href=\"settings.css\">\n    <link rel=\"stylesheet\" href=\"wgadmin.css\">#" $W/settings.html
grep -q "^WireGuard = " $W/i18n/str_en.properties || printf "\nWireGuard = WireGuard\nWireGuardStatus = Status\nWireGuardSettings = Settings\nWireGuardConfig = Config\n" >> $W/i18n/str_en.properties
echo integrate-ok
' 2>&1 | grep -q integrate-ok && echo "   ok"
echo "### done — reload the admin UI (hard refresh). WireGuard appears under Advanced."
