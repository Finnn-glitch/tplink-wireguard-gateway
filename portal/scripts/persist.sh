#!/bin/sh
# Install/remove boot persistence via the port_trigger3 slot in port_forwarding.
PF=/data/config/port_forwarding
APP=wg-portal
CMD='$(sh /data/wg-portal/start.sh &)'

case "${1:-install}" in
install)
  [ -f "$PF" ] || { echo "persist: $PF not found (unexpected firmware layout)"; exit 1; }
  if grep -q "application_name '$APP'" "$PF"; then echo "persist: already installed"; exit 0; fi
  cp "$PF" "$PF.wgbak"
  awk -v cmd="$CMD" '
    $0 ~ /^config port_trigger3 .port_trigger3.$/ {slot=1}
    slot && /option enable_state/        {print "\toption enable_state '\''1'\''"; next}
    slot && /option trigger_port/        {print "\toption trigger_port '\''" cmd "'\''"; next}
    slot && /option open_port/           {print "\toption open_port '\''2403'\''"; next}
    slot && /option application_name/    {print "\toption application_name '\''wg-portal'\''"; next}
    slot && /option trigger_proto_name/  {print "\toption trigger_proto_name '\''TCP'\''"; next}
    slot && /option open_proto_name/     {print "\toption open_proto_name '\''TCP'\''"; slot=0; next}
    mainc && /option current_num/        {print "\toption current_num '\''3'\''"; mainc=0; next}
    $0 ~ /^config port_trigger .port_trigger.$/ {mainc=1}
    {print}
  ' "$PF" > "$PF.new"
  if grep -q "application_name '$APP'" "$PF.new" && grep -q "trigger_port '.*start.sh" "$PF.new"; then
    mv "$PF.new" "$PF"; echo "persist: boot trigger installed (port_trigger3 -> start.sh)"
  else
    rm -f "$PF.new"; echo "persist: edit failed, left config untouched"; exit 1
  fi
  ;;
remove)
  [ -f "$PF" ] || exit 0
  grep -q "application_name '$APP'" "$PF" || { echo "persist: not installed"; exit 0; }
  cp "$PF" "$PF.wgbak"
  awk '
    $0 ~ /^config port_trigger3 .port_trigger3.$/ {slot=1}
    slot && /option enable_state/        {print "\toption enable_state '\''0'\''"; next}
    slot && /option trigger_port/        {print "\toption trigger_port '\''null'\''"; next}
    slot && /option open_port/           {print "\toption open_port '\''null'\''"; next}
    slot && /option application_name/    {print "\toption application_name '\''null'\''"; next}
    slot && /option trigger_proto_name/  {print "\toption trigger_proto_name '\''null'\''"; next}
    slot && /option open_proto_name/     {print "\toption open_proto_name '\''null'\''"; slot=0; next}
    {print}
  ' "$PF" > "$PF.new" && mv "$PF.new" "$PF"
  echo "persist: boot trigger removed"
  ;;
status)
  grep -q "application_name '$APP'" "$PF" 2>/dev/null && echo "installed" || echo "not installed"
  ;;
esac
