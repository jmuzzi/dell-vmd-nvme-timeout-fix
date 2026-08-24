#!/bin/bash
# Read-only diagnosis. Changes nothing.
CCTK=/opt/dell/dcc/cctk
echo "=== System ==="
cat /sys/class/dmi/id/sys_vendor /sys/class/dmi/id/product_name 2>/dev/null
echo "BIOS: $(cat /sys/class/dmi/id/bios_version 2>/dev/null)  ·  Kernel: $(uname -r)"
echo
echo "=== Intel VMD present in the NVMe path? ==="
if lspci -nn | grep -qi '8086:7d0b'; then
  echo "  ⚠️  VMD 8086:7d0b PRESENT — affected by erratum MTL016"
  lspci -nnk | grep -A2 -i 'volume management' | sed 's/^/    /'
else
  echo "  ✅ VMD 8086:7d0b not present (AHCI/native mode)"
fi
echo
echo "=== NVMe controller ==="
lspci -nnk | grep -A2 -i 'non-volatile' | sed 's/^/  /'
echo
echo "=== vmd module loaded? ==="
lsmod | grep -q '^vmd' && echo "  vmd loaded" || echo "  ✅ vmd not loaded"
echo
echo "=== Real NVMe timeouts this boot ==="
echo "  $(journalctl -k -b --no-pager 2>/dev/null | grep -cE 'nvme[0-9]+: I/O.*timeout')  (uptime: $(uptime -p))"
echo
echo "=== Other I/O errors (should be 0) ==="
echo "  $(journalctl -k -b --no-pager 2>/dev/null | grep -ciE 'nvme.*(reset|abort|controller is down)|I/O error|ext4.*error')"
echo
if [ -x "$CCTK" ]; then
  echo "=== Firmware attributes (Dell Command | Configure) ==="
  if [ "$(id -u)" -eq 0 ]; then
    echo "  $($CCTK --EmbSataRaid 2>&1 | head -1)"
    echo "  $($CCTK --AdvancedMode 2>&1 | head -1)"
    echo "  supported values:"
    $CCTK -H --EmbSataRaid 2>/dev/null | grep -i 'Arguments' | sed 's/^/    /'
    echo "    ('+' marks values supported on this machine — you want Ahci+)"
  else
    echo "  (run with sudo to query the firmware)"
  fi
else
  echo "=== Dell Command | Configure not installed ==="
  echo "  Download from dell.com/support → Drivers → 'Dell Command | Configure' (Linux)"
fi
echo
echo "=== Boot safety net ==="
[ -f /boot/efi/EFI/BOOT/BOOTX64.EFI ] 2>/dev/null && echo "  ✅ \\EFI\\Boot\\BOOTX64.EFI present (partition-GUID fallback)" || echo "  (run with sudo to check the ESP)"
