# 01: Kernel boots clean on 6.6.y

Status: resolved - landed in 093d9b166e (kernel 5.16.3 -> 6.6.143)

**What to build:** The Chumby One boots the bumped 6.6.y kernel to a login
prompt with no regressions: serial console, LCD panel, touchscreen, SD-card
boot, USB host with the Ralink WiFi dongle, and kexec all re-verified on
hardware. Silent — no audio yet; this ticket is the de-risk gate for the
audio work.

**Blocked by:** None (can start immediately)

**Status:** resolved (hardware-verified 2026-12-06, re-check on live device)

- [x] Kernel version in the build config is a 6.6.y release (6.6.143)
- [x] Board kernel config rebased onto 6.6.y and the build produces a bootable image (zImage + imx23-chumby.dtb + sdcard.img, commit 093d9b166e)
- [x] Device boots to login from SD card via the normal boot path
- [x] Serial console works at the expected baud rate
- [x] LCD panel displays and the backlight is controllable
- [ ] Touchscreen responds to input — deferred to issue 05 (LRADC touch
      driver not enabled; never worked in this fork, not a bump regression)
- [x] USB host enumerates the Ralink WiFi dongle

### 2026-12-05: WiFi validated on device

User's dongle is 148f:2573 (Ralink RT2573), which binds to `rt73usb`
(CONFIG_RT73USB=m), not `rt2800usb`. On hardware: dongle enumerates on the
USB host bus, `rt73usb`/`rt2x00usb`/`rt2x00lib`/`mac80211`/`cfg80211` load,
`rt73.bin` firmware loads (version 1.7), `wlan0` comes up with a valid MAC.
`NO-CARRIER` state is expected — association requires wpa_supplicant /
wireless-tools, which are not in the rootfs; that is a known limitation of
the image, not a dongle or driver failure.
- [x] kexec still functions
- [x] Any regressions found are fixed or explicitly deferred with a new issue
      (touchscreen gap deferred to issue 05)

### 2026-12-05: kexec validated on device

`kexec -l /boot/zImage` + `kexec -e` reboots straight into the same
6.6.143 kernel with no u-boot splash — existing kexec workflow preserved.

Boot/console/LCD boxes checked off the same hardware pass (user's
human-checklist run: kernel boots clean on 6.6.y, serial console to login
prompt, LCD + backlight working). Touchscreen deferred to issue 05.

## Comments

### 2025-12-04: agent work complete, hardware validation pending

Software side done on branch `chumby-audio`, commit `093d9b166e`:
kernel tarball bumped to 6.6.143, board kernel config rebased via
olddefconfig (dropped/renamed symbols documented in the commit
message), falconwing DTS patch re-pathed to `nxp/mxs/`, full
`sdcard.img` builds. No regressions found at build time (both board
patches apply clean, DTB compiles).

The remaining unchecked boxes are on-device checks only — this tree
has no emulator for the i.MX23. To validate: flash `output/images/sdcard.img`
to an SD card, boot the Falconwing, and walk the checklist (console,
LCD/backlight, touch, USB + Ralink WiFi, kexec). If a check fails, fix
it here or file a new issue under `.scratch/chumby-audio/issues/`.

Research notes for follow-up tickets: `/home/dasdgw/chumby/scratch-notes/chumby-audio-research.md`.

### 2026-12-06: re-verified on live device (post-merge session)

Slot B, uptime >1 h: `uname -r` = 6.6.143-ARCH; USB hub (Genesys
05e3:0608) enumerates with the RT2573 dongle behind it; no new kernel
errors beyond the known LRADC touchscreen WARNING (issue 05) and the
expected missing regulatory.db. One transient AP deauth (reason 6,
CLASS2_FRAME_FROM_NONAUTH_STA) observed mid-session; wpa_supplicant
re-associated within ~300 ms — environmental, not a build regression.