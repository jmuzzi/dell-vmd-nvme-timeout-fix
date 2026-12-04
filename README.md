# Fixing NVMe `I/O timeout, completion polled` on Intel Meteor Lake (Intel VMD / erratum MTL016)

**TL;DR** — If your Linux machine logs `nvme0: I/O tag … timeout, completion polled` and freezes
for seconds at a time, and your NVMe sits behind an **Intel VMD** controller (`8086:7d0b`), the
cause is likely **Intel erratum MTL016**, not your SSD. Switching the BIOS storage mode from
`RAID On` (VMD) to `AHCI/NVMe` removes the faulty controller from the data path.

On the machine documented here the result was immediate:

| | Before (VMD enabled) | After (AHCI) |
|---|---|---|
| NVMe timeouts per boot | **154** | **0** |
| Timeouts under 5 min of heavy I/O | dozens | **0** |

---

## Symptom

```
kernel: nvme nvme0: I/O tag 201 (f0c9) QID 1 timeout, completion polled
kernel: nvme nvme0: I/O tag 792 (1318) QID 19 timeout, completion polled
```

The system freezes for a few seconds during ordinary disk activity — taking a screenshot,
opening a PDF, compiling, running a package check. `completion polled` means the command
*did* complete: only the interrupt was lost, and the kernel had to poll for it.

There is **no data corruption** (no controller resets, no filesystem errors) — it is a
responsiveness problem.

## Root cause

Intel erratum **MTL016** for Meteor Lake VMD: the IRQ is raised before the DMA region is
visible, so the I/O is considered never completed. A kernel workaround (a dummy register read
in the VMD IRQ handler) was [proposed on LKML in Sept 2024](https://lkml.iu.edu/2409.0/02004.html)
but **was never merged** — which is why new kernels do not fix it.

Verify your kernel does not carry it:

```bash
V=$(find /lib/modules/$(uname -r) -name 'vmd.ko*'); zstd -dc "$V" | strings | grep -iE 'mtl|errat|dummy'
```

## Affected hardware

- Intel VMD controller **`8086:7d0b`** (Meteor Lake). Check with `lspci -nn | grep -i vmd`
- Confirmed on: **Dell Inspiron 16 Plus 7640** (BIOS 1.15.2, Ubuntu 24.04, kernel 7.0)
- Reported working by users on: **Dell Inspiron Plus 7440**
- Likely applies to other Meteor Lake laptops shipping with VMD/RAID enabled by default

## What does **not** fix it

Documented here so others stop wasting time and money:

| Attempt | Result |
|---|---|
| Newer kernel (6.8 → 7.0) | ❌ no change |
| Latest BIOS (1.15.2, the newest Dell publishes) | ❌ no change |
| `nvme_core.default_ps_max_latency_us=0` (disable APST) | ❌ no change |
| `pcie_aspm=performance` | ❌ no change |
| SSD firmware update | ❌ none available (LVFS/Dell) |
| Replacing the SSD | 💸 likely useless — the fault is in the chipset, not the drive |
| `nvme_core.io_timeout=5` | ⚠️ mitigates only: stalls drop from ~30 s to ≤5 s |

## The fix

The BIOS setup screen may not expose the storage mode option — but the firmware still has it.
**Dell Command | Configure (DCC)** can read and set it. DCC is not officially listed for
Inspiron, but it works (it reads the firmware HII table).

1. Download DCC for Linux from Dell's support site (Drivers → *Dell Command | Configure*),
   then install both packages:
   ```bash
   sudo dpkg -i srvadmin-hapi_*.deb
   sudo dpkg -i command-configure_*.deb
   ```
   > **Tip — finding the download:** Dell's support site usually does not list DCC for Linux
   > under Inspiron models. Search instead under a model that has official Dell Linux support,
   > such as the **Dell Latitude 7440**, and download the Linux packages from there.
2. Check what your firmware supports (read-only):
   ```bash
   sudo ./scripts/check-system.sh
   ```
   You want `EmbSataRaid` to list `Ahci+` — the `+` means supported on this machine.
3. Apply:
   ```bash
   sudo ./scripts/vmd-off.sh
   ```
   It enables `AdvancedMode` first (so the option becomes visible in the BIOS screen and you
   can revert without an OS), then sets `EmbSataRaid=Ahci`, makes the GRUB menu visible and
   regenerates the initramfs. It does **not** reboot.
4. Reboot, then verify and measure:
   ```bash
   ./scripts/check-system.sh
   ./scripts/measure-timeouts.sh 5
   ```

## Reverting

```bash
sudo ./scripts/vmd-on.sh          # back to RAID/VMD
```
or in the BIOS: **F2 → Storage → SATA/NVMe Operation → RAID On**
(visible because `AdvancedMode` was enabled).

## Before you start — please read

- **Linux only.** If you dual-boot Windows installed under RAID/VMD, it will **not** boot in
  AHCI mode without extra steps. This guide assumes a Linux-only machine.
- **Have a live USB ready and test that it boots**, ideally with the DCC `.deb` files copied
  onto it — there is at least one report of USB boot behaving differently after firmware changes.
- Root on LUKS/LVM is fine: everything is mounted by UUID, so the changed PCI path does not
  matter. Make sure your initramfs contains `nvme` and `nvme-core` (`MODULES=most` does).
- A **BIOS update may silently revert** the setting. Re-check with
  `sudo /opt/dell/dcc/cctk --EmbSataRaid` afterwards.
- Some systems require a BIOS setup password before allowing programmatic changes
  (`cctk --setuppwd=…`). Do not lose it.

## Counting timeouts correctly

Do **not** grep for `nvme.*timeout` — it matches the kernel command line when you use
`nvme_core.io_timeout=`, giving false positives. Use:

```bash
journalctl -k -b | grep -cE 'nvme[0-9]+: I/O.*timeout'
```

## Credits

Investigated on a Dell Inspiron 16 Plus 7640 running Ubuntu 24.04. The decisive clue — that
Dell Command | Configure can expose hidden BIOS options on this exact model — came from a
[Dell community thread (pt-BR)](https://www.dell.com/community/pt/conversations/inspiron-laptops/windows-e-linux-no-inspiron-16-plus-7640/67f5e56b6ecd9115e043eaf2).

## License

MIT — see [LICENSE](LICENSE).
