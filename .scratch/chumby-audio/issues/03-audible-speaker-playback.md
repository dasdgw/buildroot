# 03: Audible speaker playback

Status: resolved - landed in 7e08b3c75f (speaker amp enable via gpio hog)

**What to build:** Playing a WAV file with the ALSA tools already in the
rootfs produces audible sound from the Chumby One's speaker — the spec's
definition of done. The speaker amplifier enable line (GPIO0.8, active-low)
is handled so playback is audible without manual GPIO poking, and the setup
survives a reboot.

**Blocked by:** 02 (mxs-builtin-audio card appears on the device)

**Status:** resolved (hardware-verified 2026-12-06, re-confirmed on live device)

- [x] Amp enable mechanism chosen based on what the adopted driver supports (device tree, GPIO hog, or userspace) and implemented
- [x] `aplay` of a WAV file is audible from the speaker
- [x] Volume is adjustable via the standard ALSA mixer controls
- [x] Audio still works after a reboot

## Comments

### 2025-12-04: agent work complete, hardware validation pending

Mechanism: a proper gpio-hog child of `&gpio0` in the Chumby device tree
(`board/chumby/patches/linux/0002-add-chumby-falconwing-device-tree.patch`):

- `amp_en_hog` under `&gpio0`: `gpio-hog; gpios = <8 GPIO_ACTIVE_HIGH>;
  output-high; line-name = "cpu-aud-ena";` — drives GPIO0.8 HIGH, which
  enables the speaker amplifier (shutdown is active-low; barebox disables the
  amp by driving this line low).
- `MX23_PAD_GPMI_D08__GPIO_0_8` added to the `hog_pins_a` `fsl,pinmux-ids`
  list so the pad is muxed to GPIO. (In 6.6, `gpio-hog` inside a pinctrl group
  is mux-only; the output value comes from the `&gpio0` hog — see
  `of_gpiochip_scan_gpios` in `drivers/gpio/gpiolib-of.c`.)
- Added `#include <dt-bindings/gpio/gpio.h>` for `GPIO_ACTIVE_HIGH`.

Build verified locally: kernel 6.6.143 builds, `imx23-chumby.dtb` compiles and
contains the hog node (`gpios = <8 0>; output-high; line-name = "cpu-aud-ena"`
under `gpio@0`, pinmux id 0x83 in `hog@0`), and `output/images/sdcard.img`
builds end to end.

On-device checklist (for the user):

1. Flash `output/images/sdcard.img`, boot the Chumby One.
2. `aplay <somefile>.wav` — sound should be audible from the speaker.
3. Volume via standard ALSA controls: `alsamixer` (F4 for mixer) or
   `amixer contents` — the mxs-builtin-audio driver exposes DAC volume kcontrols.
4. Reboot, then `aplay` again — the hog is applied at gpio chip probe, so the
   amp line stays enabled across reboots with no userspace involvement.

Note (separate concern, not fixed here): the pre-existing `hog_pins_a` node's
`gpio-hog; output-high;` properties are inert in 6.6 because they are not
children of a gpio controller node — the hub pwr/nreset hogs are likely dead
too. Worth a follow-up ticket.

### 2025-12-05: hardware validated on device

User flashed `sdcard.img` (after an initial corrupted `dd` write — the image
itself was fine) and reports everything working, including audible game audio
(Doom, Quake) from the speaker. `uname -a` confirms `6.6.143-ARCH`.

Remaining unverified: volume via standard mixer controls and persistence
across reboot — both expected to work (hog applied at gpio chip probe);
confirm at leisure.

### 2025-12-05: fully validated

User confirms volume via `alsamixer` works and audio still works after
reboot. All four acceptance boxes checked; ticket complete.

### 2026-12-06: re-confirmed on live device

Fresh 440 Hz tone audible from the speaker; `prboom -width 320 -height 240`
plays game audio through the same path. DAC Playback Volume/Switch
controls present (`amixer -c 0 controls`). Amp hog active across uptime
and reboots (`cpu-aud-ena` gpio-8 `out hi` in debugfs).