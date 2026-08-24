#!/bin/bash
# Switch storage mode from RAID/VMD to native AHCI, removing the MTL016-affected
# controller from the NVMe path. Does NOT reboot.
set -euo pipefail
CCTK=/opt/dell/dcc/cctk
[ "$(id -u)" -eq 0 ] || { echo "run with sudo"; exit 1; }

echo "=========== PRE-FLIGHT ==========="
[ -x "$CCTK" ] || { echo "✗ Dell Command | Configure not found at $CCTK"; exit 1; }
[ -f /boot/efi/EFI/BOOT/BOOTX64.EFI ] || {
  echo "✗ Fallback bootloader \\EFI\\Boot\\BOOTX64.EFI missing — ABORTING."
  echo "  Without it a failed boot is much harder to recover."; exit 1; }
echo "✓ cctk found"
echo "✓ \\EFI\\Boot\\BOOTX64.EFI present (partition-GUID boot fallback)"
grep -q '^UUID=' /etc/crypttab 2>/dev/null && echo "✓ LUKS opened by UUID (PCI path change is safe)"
lsinitramfs "/boot/initrd.img-$(uname -r)" 2>/dev/null | grep -q 'nvme\.ko' && echo "✓ nvme driver present in initramfs"
echo "  current: $($CCTK --EmbSataRaid 2>&1 | head -1) | $($CCTK --AdvancedMode 2>&1 | head -1)"
if ! $CCTK -H --EmbSataRaid 2>/dev/null | grep -q 'Ahci+'; then
  echo "✗ This firmware does not report Ahci as supported. ABORTING."; exit 1
fi
echo "✓ firmware reports Ahci+ as supported"

read -rsp "BIOS setup password (leave empty if none): " PWD_; echo
PWDARG=(); [ -n "$PWD_" ] && PWDARG=(--ValSetupPwd="$PWD_")

echo; echo "=========== 1/4 advanced mode (keeps the option revertible in BIOS) ==========="
$CCTK --AdvancedMode=Enabled "${PWDARG[@]}"
echo; echo "=========== 2/4 storage mode: Raid -> Ahci ==========="
$CCTK --EmbSataRaid=Ahci "${PWDARG[@]}"
echo; echo "=========== 3/4 make GRUB menu visible (escape hatch) ==========="
sed -i 's/^GRUB_TIMEOUT_STYLE=.*/GRUB_TIMEOUT_STYLE=menu/' /etc/default/grub
sed -i 's/^GRUB_TIMEOUT=.*/GRUB_TIMEOUT=5/' /etc/default/grub
update-grub >/dev/null 2>&1; echo "✓ 5s menu"
echo; echo "=========== 4/4 initramfs ==========="
update-initramfs -u >/dev/null 2>&1; echo "✓ regenerated"

echo; echo "=================================================="
echo " Values that take effect on next boot:"
echo "   $($CCTK --EmbSataRaid 2>&1 | head -1)"
echo "   $($CCTK --AdvancedMode 2>&1 | head -1)"
echo "=================================================="
echo " REBOOT now. If it does not boot:"
echo "   • F12 → pick the disk entry (GUID fallback), or"
echo "   • F2 → Storage → SATA/NVMe Operation → RAID On, or"
echo "   • from a live USB: sudo $CCTK --EmbSataRaid=Raid"
