#!/bin/bash
# Reproducible I/O load; counts real NVMe timeouts before/after.
# Usage: ./measure-timeouts.sh [minutes]   (default 5)
set -uo pipefail
MIN="${1:-5}"; TMP="$HOME/.nvme-load-test"; mkdir -p "$TMP"
cont() { journalctl -k -b --no-pager 2>/dev/null | grep -cE 'nvme[0-9]+: I/O.*timeout' | head -1; }
echo "Kernel: $(uname -r)"
echo "VMD in path: $(lspci -nn | grep -qi '8086:7d0b' && echo YES || echo no)"
INI=$(cont); T0=$(date +%s); echo "timeouts at start: $INI"; echo "running ${MIN}min load..."
mapfile -t F < <(find "$HOME" -maxdepth 6 -type f -size +2M 2>/dev/null | shuf -n 300)
END=$(( T0 + MIN*60 ))
while [ "$(date +%s)" -lt "$END" ]; do
  printf '%s\n' "${F[@]}" | head -100 | xargs -P4 -I{} dd if="{}" of=/dev/null bs=1M status=none 2>/dev/null
  dd if=/dev/zero of="$TMP/load.bin" bs=1M count=2048 status=none conv=fsync 2>/dev/null
  rm -f "$TMP/load.bin"; printf '.'
done; echo
FIN=$(cont); DUR=$(( $(date +%s) - T0 )); DELTA=$(( FIN - INI ))
echo "=================================="
echo " duration : $((DUR/60)) min"
echo " timeouts : $DELTA"
echo "=================================="
[ "$DELTA" -eq 0 ] && echo " ✅ zero timeouts under load" || echo " ❌ still failing — VMD may still be active"
rmdir "$TMP" 2>/dev/null || true
