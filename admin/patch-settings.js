#!/usr/bin/env node
/* Patch a PRISTINE settings.min.js to add a native WireGuard category between
 * Dial-up and Wireless. Run against the .wgorig backup so it's idempotent.
 *   node patch-settings.js <file>
 * - inserts {header:"WireGuard",sub:[Status,Settings,Config]} at menu index 1
 * - adds the three route entries at section index 1
 * - bumps every later Advanced route's section index by 1 (accordion("open",idx))
 *   WITHOUT touching SMS routes that live in the same route map.
 */
const fs = require('fs');
const f = process.argv[2];
let s = fs.readFileSync(f, 'utf8');

// Advanced headers that currently sit at section index >= 1.
const shift = {
  1: ['WirelessSettings', 'WPS', 'APBridge', 'OnlineClients', 'BlackList'],
  2: ['ALG', 'VirtualServers', 'PortTriggering', 'DMZ', 'UPnP'],
  3: ['DHCPConfig'], 4: ['DataSettings'], 5: ['StorageSharing'], 6: ['PowerSaving'],
  7: ['SoftwareUpdate', 'RestoreConf', 'LoginPsw', 'Shutdown', 'TimeSettings', 'SysLog', 'DeviceInfo']
};
for (const sec of Object.keys(shift)) {
  const o = +sec, n = o + 1;
  for (const nm of shift[sec]) {
    s = s.replace(new RegExp('(' + nm + ':\\{pages:\\[[^\\]]*\\],index:\\[)' + o + ','), '$1' + n + ',');
    s = s.replace(new RegExp('(' + nm + ':\\{pages:\\[[^\\]]*\\],index:\\[)' + o + '\\]'), '$1' + n + ']');
  }
}

// insert the WireGuard header between Dial-up and Wireless in the menu array B
const mA = '{id:"Ussd"}]},{header:"Wireless"';
const mB = '{id:"Ussd"}]},{header:"WireGuard",sub:[{id:"WireGuardStatus"},{id:"WireGuardSettings"},{id:"WireGuardConfig"}]},{header:"Wireless"';
if (!s.includes(mA)) { console.error('ERR: menu anchor not found'); process.exit(2); }
s = s.replace(mA, mB);

// add WireGuard route entries (section index 1), after the Dial-up anchor
const rA = 'DialupSettings:{pages:["dialupSettings"],index:[0,0]},';
const rB = rA +
  'WireGuardStatus:{pages:["wireguardStatus"],index:[1,0]},' +
  'WireGuardSettings:{pages:["wireguardSettings"],index:[1,1]},' +
  'WireGuardConfig:{pages:["wireguardConfig"],index:[1,2]},';
if (!s.includes(rA)) { console.error('ERR: route anchor not found'); process.exit(3); }
s = s.replace(rA, rB);

fs.writeFileSync(f, s);
console.log('patched (WireGuard at menu index 1; later Advanced sections shifted +1)');
