#!/bin/sh
# Shared helpers for the WireGuard backend (POSIX sh / busybox ash).

WG_DIR=/data/wg-portal        # installed on internal flash (self-contained)
WG_BIN="$WG_DIR/bin/wg"
MOD_DIR="$WG_DIR/modules"
CONF="$WG_DIR/wg0.conf"           # user's wireguard config (wg-quick style)
SETTINGS="$WG_DIR/settings.conf"  # enabled=, killswitch=
IFACE=wg0
LAN_IF=bridge0
STATE_DIR=/tmp/wg-portal
mkdir -p "$STATE_DIR" 2>/dev/null

log() { echo "[wg-portal] $*"; }

# --- settings (simple key=value) ---
get_setting() { # $1=key $2=default
  v=$(grep -E "^$1=" "$SETTINGS" 2>/dev/null | head -1 | cut -d= -f2-)
  [ -n "$v" ] && echo "$v" || echo "$2"
}
set_setting() { # $1=key $2=value
  mkdir -p "$WG_DIR" 2>/dev/null
  touch "$SETTINGS"
  grep -v -E "^$1=" "$SETTINGS" > "$SETTINGS.tmp" 2>/dev/null || true
  echo "$1=$2" >> "$SETTINGS.tmp"
  mv "$SETTINGS.tmp" "$SETTINGS"
}

# config parsing: first value of KEY (case-insensitive) from the conf
conf_get() { # $1=key
  grep -iE "^[[:space:]]*$1[[:space:]]*=" "$CONF" 2>/dev/null | head -1 | cut -d= -f2- | sed 's/^[[:space:]]*//; s/[[:space:]]*$//'
}

# produce a wg-setconf-compatible file (strips Address/DNS/MTU/etc.)
make_wgconf() { # $1=output path
  awk '
    BEGIN{IGNORECASE=1}
    /^[[:space:]]*\[/{print; next}
    /^[[:space:]]*(PrivateKey|ListenPort|FwMark|PublicKey|PresharedKey|Endpoint|AllowedIPs|PersistentKeepalive)[[:space:]]*=/{print; next}
  ' "$CONF" > "$1"
}

modules_loaded() { grep -q '^wireguard ' /proc/modules 2>/dev/null; }

load_modules() {
  if modules_loaded; then return 0; fi
  for m in udp_tunnel ip6_udp_tunnel wireguard; do
    if ! grep -q "^$m " /proc/modules 2>/dev/null; then
      insmod "$MOD_DIR/$m.ko" || { log "insmod $m failed"; return 1; }
    fi
  done
  log "modules loaded"
}

# default-route info, echoed as "GW DEV"
wan_route() {
  ip route show default 2>/dev/null | head -1 | awk '{for(i=1;i<=NF;i++){if($i=="via")gw=$(i+1); if($i=="dev")dev=$(i+1)}} END{print gw" "dev}'
}

# resolve the Endpoint host to an IP
endpoint_ip() {
  ep=$(conf_get Endpoint); host=$(echo "$ep" | sed 's/:[0-9]*$//')
  case "$host" in
    *[a-zA-Z]*) nslookup "$host" 2>/dev/null | awk '/^Address [0-9]/{print $3; exit} /^Address: /{print $2}' | grep -E '^[0-9]+\.' | head -1 ;;
    *) echo "$host" ;;
  esac
}
