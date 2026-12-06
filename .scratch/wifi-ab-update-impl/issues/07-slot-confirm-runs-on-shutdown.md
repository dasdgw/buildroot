# 07: S42slot-confirm runs on shutdown and clears the unconfirmed marker

**What to build:** The slot-confirmation script must only act when the system
is starting, never when it is shutting down.

**Blocked by:** none

**Status:** resolved

## Finding (hardware drill, 2026-12-05)

During the acceptance drill (ticket 06), the update-arming sequence
(`fw_setenv ab_boot_target B; ab_unconfirmed 1; ab_boot_attempts 0`) was
followed by `reboot`. The reboot's shutdown sequence printed:

```
slot-confirm: confirming Slot A
slot-confirm: Slot A confirmed; fallback window closed
```

and cleared `ab_unconfirmed` back to 0 — so u-boot would never count
attempts and the one-shot fallback would never trigger.

**Root cause:** `/etc/inittab` runs `::shutdown:/etc/init.d/rcK`, and the
Buildroot `rcK` wrapper executes **every** `/etc/init.d/S??*` script with the
argument `stop`. `S42slot-confirm` ignored `$1` and ran its full
confirmation logic unconditionally. `S41wifi` has the correct `case "$1"`
guard; `S42slot-confirm` was written without one.

**Severity:** fatal to the whole A/B mechanism — every update-triggered
reboot would disarm the fallback before the new Slot was ever tested.

## Resolution

`board/chumby/rootfs-overlay/etc/init.d/S42slot-confirm` now exits unless
invoked with `start`:

```sh
case "$1" in
    start) ;;
    *) exit 0 ;;
esac
```

Verified on hardware: after patching the running board's copy, the
3-attempt fallback drill ran cleanly (see ticket 06 results).

Source: acceptance drill on Chumby One, serial log.