# Human checklist: audio on the Chumby One

Everything here is manual, on real Falconwing hardware, from the serial console.
No emulator, no synthetic assertions — the built image booted on the device is
the only seam. Source: `.scratch/chumby-audio/spec.md` (Testing Decisions +
User Stories 1–11).

## 0. Build & flash

- [X] Build with `chumby_defconfig` completes cleanly.
- [X] Write `output/images/sdcard.img` to an SD card (verify the write — a
      corrupted `dd` was seen once; re-write if boot fails oddly).
- [X] Boot the Chumby One from SD with serial console attached.

## 1. Kernel bump regression pass (do this BEFORE audio work)

- [X] Kernel boots clean on 6.6.y (`uname -a` shows 6.6.x).
- [X] Serial console works (login prompt on tty).
- [X] LCD panel + backlight work.
- [X] Touchscreen works (device is interactive).
      Verified 2026-12-05: `mxs-lradc-ts` enumerates and taps register
      coordinate events — no calibration transform needed (issue 05
      resolved).
- [X] SD-card boot path works (this is the boot method itself).
- [X] USB host works.
- [X] Ralink WiFi dongle works (networking survives). Verified 2026-12-05:
      dongle (148f:2573, RT2573) enumerates, `rt73usb` binds, `rt73.bin`
      firmware loads (v1.7), `wlan0` comes up. Association untestable —
      no wpa_supplicant in rootfs (known limitation, not a failure).
- [X] kexec works (existing workflow preserved).

## 2. Audio: card present

- [X] `aplay -l` lists an `mxs-builtin-audio` card.
- [X] `cat /proc/asound/cards` shows the same card.

## 3. Audio: audible playback

- [X] Amp enable (GPIO0.8) is asserted automatically — no manual GPIO poking.
- [X] `aplay <file>.wav` produces audible sound from the speaker.
- [x] (Optional, proven previously) game audio audible via ffmpeg/ffplay — 2026-12-06: prboom game audio audible on live device

## 4. Audio: volume control

- [X] `alsamixer` (F4 for mixer) exposes DAC volume controls and they work.
- [X] `amixer contents` lists the kcontrols. Verified 2026-12-05: `numid=1`
      'DAC Playback Volume' and `numid=2` 'DAC Playback Switch' (item 'DAC Out').

## 5. Audio: persistence

- [X] Reboot, then `aplay` again — sound works with no userspace setup
      (amp line stays enabled across reboots).

## 6. Input bring-up (issues 06–07)

These were dead on every kernel in this fork (no driver bound the pins);
the build-side work landed 2025-12-05 and hardware verification followed.

- [X] Volume knob (issue 06): verified 2026-12-05 — the `rotary-encoder`
      device appears and turning it gives ±1 relative events in the right
      direction; shipped defaults (pull-ups, gray, full-period) were
      correct first try (issue 06 resolved).
- [X] Front buttons (issue 07): verified 2026-12-05 — the gpio-keys device
      appears; the single physical button (vendor BEND/ENTER, gpio1.30)
      fires KEY_ENTER cleanly with no spurious events from the four
      unconnected pins. Mapping recorded in the issue.

## Out of scope (don't expect these to work)

- Mic capture.
- Headphone-jack auto-switch.
- USB audio dongle as a feature (documented fallback only).