#!/usr/bin/env node
// Telnet client for `busybox telnetd -l /bin/sh`: pipe a script in, capture output.
// Usage: node telnet-run.js <host> <script-path>
//    or: node telnet-run.js <host> -c "<inline command>"
const net = require('net');
const fs = require('fs');

const host = process.argv[2] || '192.168.0.1';
let script;
if (process.argv[3] === '-c') {
  script = process.argv[4];
} else {
  script = fs.readFileSync(process.argv[3], 'utf8');
}

const SENTINEL = '___WG_SHELL_DONE___';
const port = 23;
const sock = net.connect(port, host);
let out = Buffer.alloc(0);
let sent = false;
let acc = '';

// Answer telnet IAC negotiation and strip IAC from the stream.
function filterIAC(buf) {
  const clean = [];
  const replies = [];
  for (let i = 0; i < buf.length; i++) {
    if (buf[i] === 255) { // IAC
      const cmd = buf[i + 1];
      if (cmd === 251 || cmd === 252) { // WILL / WONT -> DONT
        replies.push(255, 254, buf[i + 2]); i += 2;
      } else if (cmd === 253 || cmd === 254) { // DO / DONT -> WONT
        replies.push(255, 252, buf[i + 2]); i += 2;
      } else if (cmd === 250) { // SB ... skip to SE (240)
        i += 2; while (i < buf.length && buf[i] !== 240) i++;
      } else { i += 1; }
    } else {
      clean.push(buf[i]);
    }
  }
  if (replies.length) sock.write(Buffer.from(replies));
  return Buffer.from(clean);
}

sock.setTimeout(45000);
sock.on('data', (d) => {
  const clean = filterIAC(d);
  out = Buffer.concat([out, clean]);
  acc += clean.toString('latin1');
  if (!sent && /[#$]\s*$|\/\s*#|sh-[\d.]+#|~\s*#/.test(acc)) {
    sent = true;
    sock.write('export PS1=;\n');
    sock.write(script.replace(/\r\n/g, '\n'));
    sock.write(`\necho ${SENTINEL}\nexit\n`);
  }
  if (acc.includes(SENTINEL)) {
    flush();
    sock.end();
  }
});
// Fallback: send after a short delay if no prompt arrives.
setTimeout(() => {
  if (!sent) {
    sent = true;
    sock.write('export PS1=;\n');
    sock.write(script.replace(/\r\n/g, '\n'));
    sock.write(`\necho ${SENTINEL}\nexit\n`);
  }
}, 2500);
let flushed = false;
function flush() { if (!flushed) { flushed = true; process.stdout.write(acc.split(SENTINEL)[0]); } }
sock.on('timeout', () => { flush(); sock.destroy(); });
sock.on('close', () => { flush(); process.exit(0); });
sock.on('error', (e) => { console.error('ERR', e.message); process.exit(1); });
