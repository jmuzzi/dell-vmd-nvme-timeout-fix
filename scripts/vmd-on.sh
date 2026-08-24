#!/bin/bash
# Revert to RAID/VMD (factory default).
set -euo pipefail
[ "$(id -u)" -eq 0 ] || { echo "run with sudo"; exit 1; }
/opt/dell/dcc/cctk --EmbSataRaid=Raid ${1:+--ValSetupPwd=$1}
echo "✓ reverted to Raid (VMD). Reboot to apply."
