# Textos para divulgação

## 1. Fórum Dell (pt-BR) — resposta na thread "Windows e Linux no Inspiron 16 Plus 7640"
https://www.dell.com/community/pt/conversations/inspiron-laptops/windows-e-linux-no-inspiron-16-plus-7640/67f5e56b6ecd9115e043eaf2

---
Complementando esta thread com um resultado que pode ajudar quem chegar aqui pelo mesmo caminho.

Tenho o mesmo Inspiron 16 Plus 7640 (BIOS 1.15.2, Ubuntu 24.04) e vinha sofrendo com travadas
de alguns segundos durante uso normal — tirar screenshot, abrir PDF, compilar. O log mostrava:

    nvme nvme0: I/O tag 201 (f0c9) QID 1 timeout, completion polled

A causa não é o SSD: é a errata **MTL016** do controlador Intel VMD do Meteor Lake (8086:7d0b).
A IRQ é levantada antes do DMA estar visível, e a I/O é considerada nunca concluída. Existe um
patch proposto na LKML (set/2024) que nunca foi incorporado ao kernel — por isso kernel novo e
BIOS atualizada não resolvem.

A dica desta thread (usar o Dell Command | Configure para liberar as opções avançadas) foi o
que destravou a solução. No meu caso o comando direto funcionou:

    sudo /opt/dell/dcc/cctk --AdvancedMode=Enabled
    sudo /opt/dell/dcc/cctk --EmbSataRaid=Ahci

Resultado após reiniciar: o VMD sumiu do lspci e os timeouts zeraram — **154 no boot anterior,
0 depois**, inclusive sob carga pesada de disco. Nenhum dado é tocado: muda só como o
controlador se apresenta ao sistema.

Documentei tudo (diagnóstico, o que NÃO resolve, scripts de aplicar/reverter e as medições):
https://github.com/jmuzzi/dell-vmd-nvme-timeout-fix

Observação importante para quem tem dual boot: o Windows instalado em modo RAID não inicia em
AHCI sem passos adicionais. No meu caso a máquina é só Linux.

---

## 2. Reddit — r/linuxhardware (ou r/Dell)
Título: **Intel Meteor Lake VMD erratum MTL016 causes `nvme: I/O timeout, completion polled` — fix: switch BIOS storage mode to AHCI (154 timeouts/boot → 0)**

---
My Dell Inspiron 16 Plus 7640 (Core Ultra 7 155H, Ubuntu 24.04) froze for seconds at a time
during ordinary disk activity. dmesg was full of:

    nvme nvme0: I/O tag 201 (f0c9) QID 1 timeout, completion polled

Things that did NOT fix it: newer kernel (6.8 → 7.0), latest BIOS, disabling APST
(`nvme_core.default_ps_max_latency_us=0`), `pcie_aspm=performance`, SSD firmware (none exists
for the OEM drive). I was about to spend ~US$700 on a new SSD.

Root cause: **Intel erratum MTL016** — the Meteor Lake VMD controller (8086:7d0b) raises the IRQ
before the DMA region is visible. A VMD patch was proposed on LKML in Sept 2024 and never merged,
which is why no kernel version helps.

Fix: take VMD out of the path by switching the storage mode to AHCI. The option is hidden in the
BIOS on this model, but Dell Command | Configure can set it (it works on Inspiron even though
Dell doesn't list it as supported):

    sudo /opt/dell/dcc/cctk --AdvancedMode=Enabled
    sudo /opt/dell/dcc/cctk --EmbSataRaid=Ahci

Result: 154 timeouts on the previous boot → **0**, including under 5 minutes of sustained I/O
load. LUKS/LVM root was unaffected (everything mounts by UUID).

Full write-up, scripts (apply/revert/benchmark) and measurements:
https://github.com/jmuzzi/dell-vmd-nvme-timeout-fix

Caveat: Windows installed under RAID/VMD will not boot in AHCI without extra steps.

---

## 3. LKML — resposta na thread do patch VMD/MTL016
Thread: "[PATCH] PCI: vmd: Delay interrupt handling on MTL VMD controller"
https://lkml.iu.edu/2409.0/02004.html
Enviar para: linux-pci@vger.kernel.org (e Cc: os participantes da thread)
Assunto: Re: [PATCH] PCI: vmd: Delay interrupt handling on MTL VMD controller

---
Hi,

Reporting a real-world data point that confirms this erratum still bites users, since the
workaround discussed in this thread does not appear to have landed.

Hardware: Dell Inspiron 16 Plus 7640, Core Ultra 7 155H, VMD 8086:7d0b (subsystem 1028:0c94),
SK hynix PVC10 NVMe. Ubuntu 24.04, kernel 7.0.

Symptom, dozens of times per hour under I/O load:

    nvme nvme0: I/O tag 201 (f0c9) QID 1 timeout, completion polled

Measured 154 such events in a single boot, and 104 in 51 minutes during a heavy build.
Not reproducible with any data corruption — no controller resets, no filesystem errors.

Ruled out: kernel 6.8 vs 7.0 (no difference), latest vendor BIOS, APST disabled
(nvme_core.default_ps_max_latency_us=0), pcie_aspm=performance, and SSD firmware
(none available for this OEM drive). `nvme_core.io_timeout=5` only shortens each stall.

Disabling VMD in firmware (Dell storage mode RAID → AHCI, so the NVMe attaches natively at
02:00.0 instead of behind the VMD domain) eliminates the problem completely: **zero** timeouts
on the boot and zero under a 5-minute sustained I/O load.

That is consistent with the erratum being in the VMD interrupt path, and suggests the dummy-read
workaround discussed here would benefit users who cannot or do not want to disable VMD.

Happy to test a patch on this hardware if that is useful.

Details and measurements: https://github.com/jmuzzi/dell-vmd-nvme-timeout-fix
