# Spec: audio on the Chumby One (Falconwing)

Status: resolved (all seven implementation tickets landed; see issues/)

## Problem Statement

The Chumby One (Falconwing, Freescale i.MX233) currently boots a kernel with
no audio support: the ALSA card for the SoC's built-in codec never appears,
and the speaker is silent. The user wants sound out of the device — for the
widget UI, media playback, and general use — without giving up the modern
mainline-based system the rest of this tree already provides.

## Solution

Enable the i.MX233 **built-in codec** by adopting the working modern-kernel
port of the vendor **mxs-builtin-audio** driver stack (the xaelsouth
`feature/imx23` Buildroot branch, proven on the iMX233 EVK at Linux 6.6.y),
bumping this tree's kernel from 5.16.3 to 6.6.y as part of the same effort,
and adapting the existing Chumby device tree to the adopted driver's
bindings — including the speaker amplifier enable line. The result: an
`mxs-builtin-audio` ALSA card on the device with audible speaker playback via
standard ALSA userspace tools already present in the rootfs.

## User Stories

1. As a Chumby One owner, I want `aplay -l` to list an `mxs-builtin-audio` sound card, so that the system exposes the built-in codec as a standard ALSA device.
2. As a Chumby One owner, I want `aplay` of a WAV file to produce audible sound from the speaker, so that the device can actually make noise.
3. As a Chumby One owner, I want the speaker amplifier to be enabled automatically during playback, so that I don't have to poke GPIOs by hand for sound to be audible.
4. As a Chumby One owner, I want volume control via standard ALSA mixer controls, so that I can adjust loudness with `amixer`/`alsamixer` already in the rootfs.
5. As a Chumby One owner, I want audio to keep working across reboots, so that the setup isn't a one-session demo.
6. As a Chumby One owner, I want the kernel bump to 6.6.y to not regress the LCD panel, so that the display keeps working after the upgrade.
7. As a Chumby One owner, I want the touchscreen to keep working after the kernel bump, so that the device remains interactive.
8. As a Chumby One owner, I want the serial console to keep working after the kernel bump, so that I can always debug the device.
9. As a Chumby One owner, I want SD-card boot to keep working after the kernel bump, so that the normal boot path is unaffected.
10. As a Chumby One owner, I want USB host and the Ralink WiFi dongle to keep working after the kernel bump, so that networking and peripherals survive the upgrade.
11. As a Chumby One owner, I want kexec to keep working after the kernel bump, so that the existing kexec-based workflow is preserved.
12. As a maintainer, I want the adopted driver patches to carry attribution to their author, so that provenance is respected and traceable.
13. As a maintainer, I want the adopted patches to live under this repo's board patch directory with this repo's numbering, so that the build applies them reproducibly like every other kernel patch.
14. As a maintainer, I want only the audio-relevant patches and their hard dependencies adopted, so that unrelated work (TV-out, PXP, NAND fixes) doesn't sneak in and expand the blast radius.
15. As a maintainer, I want the kernel configuration changes recorded in the board's kernel config file, so that the config stays the single source of truth for the build.
16. As a maintainer, I want the Chumby device tree adapted to the adopted driver's expected bindings, so that the driver probes the correct registers, clocks, and DMA channels.
17. As a maintainer, I want a fallback path (USB audio dongle) documented, so that there is a known-good workaround if the built-in codec route stalls.
18. As a future maintainer, I want the glossary terms (built-in codec, SAIF, mxs-builtin-audio, amp enable) to be the vocabulary used in issues and commits, so that "audio" never stays ambiguous.
19. As a future maintainer, I want the kernel-version decision recorded as an ADR, so that the reasoning behind 6.6.y and the rejected alternatives survives me.
20. As a future maintainer, I want capture and headphone auto-switch explicitly marked out of scope, so that nobody assumes they work or re-litigates the deferral.

## Implementation Decisions

- **Kernel version**: bump from 5.16.3 to 6.6.y in the same effort as audio
  enablement, not separately (ADR-0001). The audio patch series is written
  against 6.6 and depends on companion i.MX23 clock/DT-binding fixes tuned for
  that tree; backporting down to 5.16 was rejected as unproven work.
- **Driver source**: adopt the `mxs-builtin-audio` patch series from the
  xaelsouth `feature/imx23` Buildroot branch rather than porting the 2.6.35
  vendor driver from scratch. Attribution to the author in patch headers.
- **Patch scope**: audio patches plus their hard dependencies only (clock
  DT-binding header, virtual-IRQ support if required by the series). The
  minimal dependency set is determined by trial build. TV-out, PXP, and NAND
  fixes from the same branch are excluded.
- **Vendor kernel rejected**: no Olimex mainline audio driver exists; the
  2.6.35/3.x vendor kernels would regress kexec, cpufreq, DRM/mxsfb, and the
  musl-friendly userspace this tree targets.
- **Device tree**: keep the existing Chumby Falconwing device-tree patch as
  the base, reconciling its codec/CPU-DAI/card nodes with the bindings the
  adopted driver expects (cross-checked against the reference branch's EVK
  device tree).
- **Amp enable**: GPIO0.8 (active-low amplifier shutdown) must be asserted for
  audible playback; the mechanism (device-tree property, GPIO hog, or
  userspace) is chosen based on what the adopted driver supports.
- **Userspace**: no new packages — the rootfs already ships ALSA utils, aumix,
  and ffmpeg/ffplay, which cover the verification and playback needs.
- **Fallback**: USB audio (already enabled as a module in the kernel config)
  is documented as the escape hatch, not a deliverable.

## Testing Decisions

- **One seam, the highest possible**: the complete built system image booted on
  real Falconwing hardware, verified from the serial console. No unit tests,
  no emulation — the i.MX23 has no usable emulator, and synthetic build-time
  assertions were rejected as noise (a missing symbol or module fails loudly
  at this seam anyway).
- **What makes a good test here**: external behavior only — card present in
  the ALSA device list, audible output from the speaker, and the existing
  feature checklist (console, LCD, touchscreen, SD boot, USB/WiFi, kexec)
  re-verified after the kernel bump. The kernel-bump issue's validation
  checklist *is* its test plan.
- **Prior art**: none in this repo — embedded Buildroot boards are validated
  by booting images on hardware; the reference branch's published serial boot
  logs are the model for what "working" looks like.

## Out of Scope

- Mic capture (the vendor driver's capture path is messier and unneeded for
  the first milestone).
- Headphone-jack auto-switch via the detect pin.
- TV-out, PXP, and NAND improvements available in the reference branch.
- Any non-audio kernel version work beyond what the bump requires.
- USB audio dongle support as a feature (fallback only).

## Further Notes

- The kernel bump is the risk carrier: it touches LCD, touchscreen, USB, WiFi,
  and kexec validation beyond audio. De-risk by confirming a clean 6.6 boot
  before starting the audio patch adoption (issues are sequenced accordingly).
- The existing Chumby device tree already contains the vendor codec nodes;
  they are currently dead weight because no driver in 5.16 binds to them —
  after adoption they become live, possibly reshaped to the adopted bindings.
- Terminology: use the `GLOSSARY.md` terms (built-in codec, SAIF,
  mxs-builtin-audio, amp enable) in issues and commit messages.
- Reference implementation: `xaelsouth/buildroot` branch `feature/imx23`,
  kernel patch directory for 6.6.143, plus the author's published EVK boot
  logs showing the card registering and appearing in the ALSA device list.