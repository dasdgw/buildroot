# Chumby Falcon Buildroot

Buildroot fork producing the Linux system image for the Chumby One (Falconwing)
on the Freescale i.MX233 SoC.

## Language

### Update mechanism

**Slot**:
One complete bootable system image on the SD card — a boot-vfat (zImage+dtb)
plus a rootfs-ext4 pair. Exactly one slot is active at a time; an update writes
to the inactive slot and flips which one u-boot boots.
_Avoid_: partition (a slot spans more than one partition), bank, image pair

**One-shot fallback**:
A u-boot behavior where the newly-written slot is booted exactly once; if it
fails to come up, the boot attempt counter in the u-boot env trips and the
next boot automatically returns to the previous slot. A hung first boot is
made recoverable by the hardware watchdog resetting the SoC.
_Avoid_: rollback (implies a full RAUC-style policy), retry

**Slot confirmation**:
The step by which the booted Linux clears the unconfirmed-boot marker
(`fw_setenv boot_unconfirmed=0`), proving the new slot works and ending the
fallback window.
_Avoid_: activation ack, boot ack

### Audio

**Built-in codec**:
The audio DAC/ADC integrated into the i.MX233 SoC itself, at the audio-out
(0x80048000) and audio-in (0x8004c000) register blocks. Not an external chip.
_Avoid_: onboard codec, internal sound chip

**SAIF**:
The Serial Audio Interface of the i.MX233 — the digital link between the CPU
and an audio codec. The mainline `mxs-saif` driver targets SAIF plus an
external I²C codec (e.g. SGTL5000); the Chumby One does not use this path.
_Avoid_: SSI, I2S (loosely)

**mxs-builtin-audio**:
The ALSA sound card and driver stack for the i.MX233 built-in codec
(`fsl,mxs-builtin-codec` / `fsl,mxs-builtin-cpu-dai` bindings). Vendor-origin
code, never upstreamed; carried as out-of-tree kernel patches.
_Avoid_: mxs audio, i.MX23 sound (ambiguous — say which of the three terms)

**Amp enable**:
GPIO0.8 on the Chumby One, active-low shutdown input of the speaker amplifier.
Playback is silent without it. Distinct from the codec, which lives in the SoC.
_Avoid_: audio enable, PA enable