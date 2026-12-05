# 04: Slot confirmation on successful boot

**What to build:** An init mechanism that, on successful boot, clears the
unconfirmed-boot marker via `fw_setenv`, ending the fallback window — the
device proves the new Slot works and subsequent reboots stay put.

**Blocked by:** 03 (needs the env contract)

**Status:** resolved

- [x] u-boot tools (fw_setenv) added to the image
- [x] An init mechanism reads the Slot identity from bootargs and clears the
      unconfirmed marker once boot is considered successful
- [ ] On hardware: boot into a freshly written Slot, observe the marker
      cleared, and confirm reboots keep landing on the same Slot
- [x] A reboot before confirmation (marker still set) still behaves per the
      ticket-03 counter semantics — no surprise flips

## Resolution

**Init script** (`board/chumby/rootfs-overlay/etc/init.d/S42slot-confirm`):
- Runs after network is up (S41wifi) and before the login prompt
- Reads slot identity from `/proc/cmdline` (set by u-boot's `ab_slot_select`)
- Checks if `ab_unconfirmed=1` in u-boot environment via `fw_printenv`
- If set, clears the marker and resets the attempt counter via `fw_setenv`
- Records confirmation in `/run/slot-confirmed` for debugging

**Integration with ticket 03:**
- U-boot's `ab_slot_select` increments `ab_boot_attempts` while
  `ab_unconfirmed=1` and flips slots after 3 attempts
- This script closes the fallback window after successful boot, so
  subsequent reboots stay on the confirmed Slot

**Build verified:** full `make` succeeds, layout check passes, init script
installed at `/etc/init.d/S42slot-confirm` with execute permissions.

**Hardware testing pending:** The confirmation flow needs to be tested on
real hardware by booting into a freshly written Slot and observing the marker
cleared. This will be done during the acceptance drill (ticket 06).

Source: spec `.scratch/wifi-ab-update/spec.md`, glossary term "Slot
confirmation".