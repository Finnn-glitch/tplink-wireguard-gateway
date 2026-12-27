# WireGuard for the TP-Link M7350

Modifies your **TP-Link M7350 (v5)** to support **WireGuard**, configured from a native **WireGuard** section in the router's admin interface.

WireGuard runs as a **kernel module**, built from TP-Link's GPL source — the stock firmware ships neither TUN nor WireGuard. One command installs everything; no SD card required.

---

## Features

- **Native admin-UI integration** — a *WireGuard* category under **Advanced**:
  - **Status** — live state, endpoint, last handshake, RX/TX, Enable/Disable switch
  - **Settings** — *Force IPv4* and *Kill-switch* toggles
  - **Config** — paste your WireGuard client config and Save
  - **Force IPv4** — enable if the endpoint only answers on IPv4.
  - **Kill-switch** — in full-tunnel mode, block clients if the tunnel drops.
- **In-kernel WireGuard**, built against the exact GPL kernel so the module loads unsigned.
- **Automatic routing** from `AllowedIPs`: `0.0.0.0/0` → full tunnel; a subnet → split tunnel.
- **IPv4 endpoint forcing** for IPv4-only servers.
- **Survives reboot** via the firmware's port-trigger mechanism.

---

## Requirements

- A computer with **Node.js**.
- The computer connected to the hotspot over **Wi-Fi** or **USB tethering** (device at `192.168.0.1`).
- A **TP-Link M7350 hardware v5** (also roots M7350 v3/v9 and M7310 v1; others untested).

> Kernel modules are **prebuilt** for Linux 3.18.20 / armv7 (mdm9607), vermagic `3.18.20 preempt mod_unload ARMv7 p2v8`.

---

## Install

```sh
./install.sh            # add --ip <addr> if the device isn't at 192.168.0.1
```

1. **Root** the device via its admin interface to open a telnet shell.
   - hw **v3 / M7310**: automatic.
   - hw **v5 / v9**: opens a local proxy; log in once at `http://127.0.0.1:4000`.
2. Copy modules + `wg` + backend scripts to `/data/wg-portal` and load them.
3. Integrate the **WireGuard** section into the admin UI and register boot auto-start.

Then open **`http://192.168.0.1`** → **Advanced → WireGuard**, paste your config under **Config**, enable under **Status**.

---

## How it works

| Layer | What |
|-------|------|
| **Kernel** | `wireguard.ko` (+ `udp_tunnel`, `ip6_udp_tunnel`) built from the M7350 GPL kernel; loaded at boot. |
| **Backend** | Shell scripts on `/data/wg-portal` (`wg-up`/`wg-down`/`wg-status`) drive `wg` + `ip` + `iptables` for tunnel, routing, NAT, MSS-clamp and the on-screen indicator. |
| **UI** | A *WireGuard* category injected into the admin SPA (`settings.min.js` menu + routes, `advHTML/` templates, `wgadmin.js` controllers, help pages, icon). |
| **Glue** | A root CGI `/cgi-bin/wg` reads/writes the config and applies the tunnel, gated by the admin session (IP-or-token). |

---

## Package layout

| Path | Role |
|------|------|
| `install.sh` | one-command installer |
| `prebuilt/` | kernel modules + `wg` + `wgind` (display) |
| `portal/` | on-device backend: tunnel up/down/status, boot start, persistence, indicator |
| `admin/` | admin-UI integration: templates, controllers, CSS/icon, help, root CGI |
| `installer/` | host-side helpers: rooting, file push/pull over telnet, device + admin integration |

---

## Maintenance / uninstall

From a shell on the device (`telnet 192.168.0.1`):

```sh
sh /data/wg-portal/stop.sh                       # bring the tunnel down
sh /data/wg-portal/scripts/persist.sh remove     # drop the boot auto-start
rm -rf /data/wg-portal                            # remove the backend
```

Admin-UI files live under `/WEBSERVER/www` with `.wgorig` backups. A firmware update overwrites them; re-run `./install.sh` (or `installer/admin-integrate.sh`) to restore.

---

## Security

- The backend CGI runs as root and is gated by the router's admin session (same `verifyIpOrToken` check the stock CGIs use).
- The WireGuard private key is stored at `/data/wg-portal/wg0.conf` (mode 600) on internal flash.

## Legal

For use on hardware you own. Rooting uses a known command-injection in the stock admin interface. Kernel modules are built from TP-Link's GPL-licensed kernel source. No warranty.
