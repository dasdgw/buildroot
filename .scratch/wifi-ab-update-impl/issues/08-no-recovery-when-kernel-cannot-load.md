# 08: No automatic recovery when the target Slot's kernel cannot load

**What to build:** A recovery path for the failure mode where u-boot cannot
load the kernel at all from the target Slot — currently the device sits at
the u-boot prompt forever with nobody at the serial cable.

**Blocked by:** none

**Status:** wontfix

## Triage decision (2026-12-05, maintainer)

**Wontfix for now.** The update script verifies image integrity (sha256)
*before* flipping the boot target (spec story 5), so a corrupt transfer can
never make the device unbootable. This failure mode needs SD-card-level
corruption, and a serial cable is an acceptable rescue for that case. Noted
as a possible future customer-friendliness improvement (u-boot self-reset on
failed kernel load, bounded by the attempt counter).

## Finding (hardware drill, 2026-12-05)

With Slot B's `/boot/zImage` renamed away and `ab_boot_target=B`
(`ab_unconfirmed=1`), each boot runs `ab_slot_select` (counter increments
correctly), then `loadzimage` fails and `CONFIG_BOOTCOMMAND` simply ends —
u-boot drops to the interactive prompt. Nothing resets the board:

- The attempt counter only advances when u-boot runs, and u-boot only runs
  again after a reset.
- The i.MX23 hardware watchdog is **not** armed: `BR2_PACKAGE_WATCHDOG=y`
  installs `/sbin/watchdog`, but no init script starts it, and u-boot does
  not enable the WDT either. (The `[watchdogd]` kernel thread is the
  kernel-internal soft daemon, not the hardware WDT.)

So the counter-based fallback only helps when the kernel *loads* but then
hangs (watchdog path) or panics-and-reboots. A missing/corrupt kernel image
— exactly what a half-finished update can produce — leaves the device dead
until someone plugs in a serial cable.

## Related

The *other* half of the drill finding — the hang case, where the kernel
loads but hangs — was a genuine spec gap (story 7 requires watchdog-based
recovery, but nothing started the daemon). That is tracked separately as
ticket 09.

Source: acceptance drill on Chumby One, serial log.