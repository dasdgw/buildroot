# 22: S40watchdog lacks the executable bit — watchdog daemon never starts

**What to build:** make the hardware watchdog daemon actually start on
every boot, so the hang-recovery path (WDT reset + one-shot fallback)
is armed without manual intervention.

**Blocked by:** none

**Status:** resolved

## Found during ticket 06 acceptance drill (2026-12)

Full update cycle passed, then post-boot verification found the
userspace `watchdog` daemon absent from the process list. Root cause:

- `board/chumby/rootfs-overlay/etc/init.d/S40watchdog` is committed
  with git mode `100644` (every other init script is `100755`).
- `/etc/init.d/rcS` forks non-`.sh` scripts directly (`$i start`), so
  the script fails with exit 126 ("cannot execute") on every boot.
  rcS has no `set -e`, so the rest of boot continues — which is why
  WiFi/SSH/slot-confirm all worked and masked the failure.
- Result: the WDT is initialized by the kernel (19 s heartbeat) but
  never armed, because only an open of `/dev/watchdog*` arms it. A
  hung system would never reset.

The earlier hang drill (ticket 06 results, 2026-12-05) passed with the
daemon started manually — the auto-start path was never exercised.

## Fix sketch

`chmod +x` the overlay file (and commit the mode change), rebuild, and
verify on the next update cycle that the daemon is running after boot
without manual start. A boot-time check (e.g. rcS logging, or the
drill checklist) could catch this class of bug earlier.

## Resolution (2026-12-06)

- Commit `6a21c9addc` — mode change 100644 → 100755 on the overlay file.
- Rebuilt; `debugfs` confirms mode 0755 inside the new rootfs.ext2.
- Hardware-verified in update cycle 2 (ticket 06 drill): after reboot
  into Slot B the daemon was running automatically (PID 119, fd 4 →
  /dev/watchdog0, petting per /etc/watchdog.conf interval=10) with no
  manual start.
- Scanned the rest of rootfs-overlay for the same bug: no other script
  lost its executable bit.