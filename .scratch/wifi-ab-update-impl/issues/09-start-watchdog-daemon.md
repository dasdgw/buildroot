# 09: Start the hardware watchdog daemon at boot

**What to build:** The i.MX23 hardware watchdog must actually protect the
device: a daemon pets the WDT while Linux is healthy, and a hang becomes an
automatic SoC reset that feeds u-boot's One-shot fallback counter.

**Blocked by:** none

**Status:** resolved

## Finding (hardware drill, 2026-12-05)

Spec story 7 requires hang protection: "hardware watchdog reset plus a
boot-attempt counter in u-boot". `BR2_PACKAGE_WATCHDOG=y` installs
`/sbin/watchdog`, but buildroot ships no init script for it and the board
had none — the daemon never ran, so the hang case was unimplemented, not
just untested.

## Hardware facts (verified on the board)

- Only one hardware WDT exists: `stmp3xxx_rtc_wdt` (the i.MX23 RTC-block
  watchdog). No `imx2-wdt` driver in the kernel. Canonical node:
  `/dev/watchdog0` (per `/sys/class/watchdog/watchdog0/dev` = 250:0).
- Driver timeout is configurable 1 s .. ~49 days; default 19 s.
- `WDIOF_MAGICCLOSE`: a clean close (what the daemon does on SIGTERM) stops
  the WDT — normal reboots never trip it. An unclean death (hang, kill -9)
  leaves it running — exactly the hang protection we need.

## Resolution

- `board/chumby/rootfs-overlay/etc/init.d/S40watchdog` — new init script
  (start/stop via `start-stop-daemon`; stop lets the daemon magic-close).
- `board/chumby/rootfs-overlay/etc/watchdog.conf` — new overlay (replaces
  the package default): `watchdog-device=/dev/watchdog0`, `interval=10`
  (two ping chances inside the 19 s window), `max-load=30` (load-based
  resets effectively off; a soft lockup already stops the petting loop).

Hardware verification: see ticket 06 results (hang drill).

Source: acceptance drill on Chumby One; spec `.scratch/wifi-ab-update/spec.md`
story 7 and hang-protection sketch.