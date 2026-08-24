# Evidence — Dell Inspiron 16 Plus 7640

## Test machine
| | |
|---|---|
| Model | Dell Inspiron 16 Plus 7640 (Reg. P132F / P132F002) |
| CPU | Intel Core Ultra 7 155H (Meteor Lake) |
| VMD controller | `8086:7d0b` (Dell subsystem `1028:0c94`) |
| SSD | SK hynix PVC10 1 TB, M.2 2230, DRAM-less (HMB), FW `61001171` |
| BIOS | 1.15.2 (newest published by Dell as of Aug 2026) |
| OS | Ubuntu 24.04.4, kernel 7.0.0-30 |
| Root | LUKS → LVM → ext4 (mounted by UUID) |

## Before (VMD / `EmbSataRaid=Raid`)

Timeouts per boot, counted with `grep -cE 'nvme[0-9]+: I/O.*timeout'`:

| Boot | Duration | Timeouts | Notes |
|---|---|---|---|
| Aug 17 | 6 h 46 | 95 | normal use; 73 of them during 3 h of heavy work |
| Aug 16 | 51 min | 104 | heavy R package build |
| Aug 24 (last VMD boot) | full session | **154** | |

Typical message:
```
nvme nvme0: I/O tag 201 (f0c9) QID 1 timeout, completion polled
```

PCI topology while affected:
```
0000:00:0e.0  Intel VMD NVMe RAID Controller [8086:7d0b]  driver: vmd
     └── 10000:e1:00.0  SK hynix NVMe [1c5c:1f69]  driver: nvme
```

## After (`EmbSataRaid=Ahci`)

```
02:00.0  SK hynix NVMe [1c5c:1f69]  driver: nvme      ← native PCIe, no VMD
```
- `8086:7d0b` no longer listed by `lspci`
- `vmd` module not loaded
- **0 timeouts** on the boot
- **0 timeouts** after a 5-minute controlled load (parallel reads of 120 large files +
  repeated 2 GB writes with fsync) — the same load that previously produced dozens
- 0 controller resets, 0 I/O errors, 0 ext4 errors

## Things tried that did not help
Newer kernel (6.8 → 7.0), latest BIOS, `nvme_core.default_ps_max_latency_us=0`,
`pcie_aspm=performance`, checking for SSD firmware updates (none exist for this OEM drive).
`nvme_core.io_timeout=5` only shortened each stall from ~30 s to ≤5 s.

## Note on the SSD
The drive is DRAM-less (allocates a 64 MiB Host Memory Buffer), which made it a natural
suspect. It was not the cause: the same drive shows zero timeouts once VMD is out of the path.
