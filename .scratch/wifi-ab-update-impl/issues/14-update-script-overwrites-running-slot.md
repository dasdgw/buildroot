# 14: update-chumby.sh overwrites the running slot (stdout capture in `local var=$(func)`)

**What to build:** The desk-side update script must only ever target the
inactive Slot. Selecting the running Slot must be impossible, not merely
unlikely.

**Blocked by:** none

**Status:** resolved (target-selection fix verified live; Slot A re-flash in progress)

## Finding (2026-12-06)

First live run of the acceptance drill printed `Target slot: A` while the
board was booted **from** Slot A. Root cause, in `main()`:

```bash
local current_slot=$(get_current_slot)
```

`get_current_slot()` calls `log_info` (which wrote to **stdout**) before
echoing the slot, so the command substitution captured the log lines too:
`current_slot` became a multi-line string, never equal to `"A"`, and
`get_inactive_slot()` fell through to its `else` branch — returning `"A"`.
The script then began streaming `rootfs.ext2` to `/dev/mmcblk0p3`, the
**mounted, running** root filesystem.

## Impact

- Killed after ~40 s, but not before overwriting p3's ext4 metadata. The
  kernel logged live corruption (`ext4_map_blocks: ... mapped to illegal
  pblock ... Data will be lost`) and every external binary segfaulted as
  its pages were re-read from the damaged disk.
- The board hung with **no software reset path**: no `CONFIG_MAGIC_SYSRQ`
  on this kernel, and killing the watchdog petter *disarmed* the hardware
  WDT instead of letting it expire (`stmp3xxx_rtc_wdt` has
  `WDIOF_MAGICCLOSE` — closing `/dev/watchdog0` stops the timer).
- Recovery required a physical power cycle, catching the u-boot autoboot
  window on serial, and pointing `ab_boot_target` at Slot B. Slot B's
  rootfs also turned out to carry the CHANGEME WiFi template (its S41wifi
  predates the ticket-10 fix), so B was provisioned over serial before it
  could be reached over SSH.

## Secondary finding (unverified)

`check_target_not_mounted` passed even though p3 *was* the running rootfs.
Likely cause: when the kernel mounts root by UUID/PARTUUID, `/proc/mounts`
lists `/dev/root` (or the UUID), not `/dev/mmcblk0p3`, so the `mount | grep`
check misses it. Could not verify before the board hung. With the new
target≠current guard this check is defense-in-depth only.

## Fix

- `log_info`/`log_warn` now write to **stderr** (matching `log_error`), so
  command substitutions can only capture explicitly echoed values.
- `main()` gained a hard guard: die if slot selection ever produces
  `inactive == current`.
- Verified live on the recovery run: `Current slot: B` → `Target slot: A`.

## Follow-ups

- After Slot A re-flashes and boots, run a second update cycle to bring
  Slot B current (its rootfs predates tickets 07/09/10 fixes).
- Consider documenting the WDT magic-close behavior in the recovery notes
  (handoff): killing the petter disarms the WDT; a hung *system* still
  lets it expire because the petter cannot run.