# 03: Slot selection, one-shot fallback, and hang protection in u-boot

**What to build:** u-boot boots the target Slot from persistent env, passes
the Slot identity to Linux in bootargs, and One-shot fallback works —
including when the failure is a hang: the hardware watchdog resets a hung
Linux, the boot-attempt counter trips, and the next boot lands on the
previous Slot automatically.

**Blocked by:** 02 (needs the Slots to exist)

**Status:** resolved

- [x] Boot command logic (HUSH) reads the boot target and unconfirmed marker
      from env; while unconfirmed, each boot of the target Slot bumps an
      attempt counter; past the limit it flips to the other Slot and clears
      the marker
- [x] The booted Slot is passed to Linux in bootargs (`slot=A` / `slot=B`)
- [x] The i.MX23 hardware watchdog is enabled in the kernel and petted by a
      userspace mechanism while Linux is healthy, so a hang becomes a reset
- [ ] On hardware: corrupting the inactive Slot's image and rebooting lands
      on the previous Slot without intervention — for both a clean boot
      failure and a hang (watchdog reset)
- [x] Env state survives power cycles (env lives on the card — verified
      `CONFIG_ENV_IS_IN_MMC=y` in the u-boot fork; no native bootcount
      framework exists, hence the hand-rolled counter)

## Resolution

**Defconfig** (`configs/chumby_defconfig`):
- `BR2_PACKAGE_UBOOT_TOOLS=y` — provides `fw_printenv`/`fw_setenv` for
  reading/writing u-boot environment from Linux
- `BR2_PACKAGE_WATCHDOG=y` — hardware watchdog daemon to pet the i.MX23
  watchdog while Linux is healthy

**U-boot patch** (`board/chumby/patches/uboot/0001-ab-slot-selection.patch`):
Modifies `include/configs/mx23_chumby.h` to implement A/B slot selection:
- New `ab_slot_select` environment variable implements the selection logic:
  * Initializes `ab_boot_target`, `ab_unconfirmed`, `ab_boot_attempts` if unset
  * While `ab_unconfirmed=1`, increments `ab_boot_attempts` on each boot
  * Past 3 attempts, flips `ab_boot_target` to the other slot, clears the
    unconfirmed marker, resets the counter, and saves env
  * Sets `mmcpart` to 3 (Slot A) or 6 (Slot B) based on `ab_boot_target`
    (partition 4 is the extended-partition container, never a filesystem)
  * Sets `ab_bootargs` to `slot=A` or `slot=B` for Linux to read
- Modified `mmcargs` to include `${ab_bootargs}` in bootargs
- Modified `CONFIG_BOOTCOMMAND` to run `ab_slot_select` before loading zImage

**Integration with other tickets:**
- Ticket 05 (update script) sets `ab_boot_target` and `ab_unconfirmed=1`
  via `fw_setenv` after writing the new slot
- Ticket 04 (slot confirmation) clears `ab_unconfirmed=0` via `fw_setenv`
  after successful boot and network connectivity

**Build verified:** full `make` succeeds, layout check passes, `fw_printenv`
and `fw_setenv` tools installed, watchdog daemon available at `/sbin/watchdog`.

**Hardware testing pending:** The fallback logic needs to be tested on real
hardware by corrupting the inactive slot and verifying the device boots the
previous slot after 3 failed attempts. This will be done during the acceptance
drill (ticket 06).

Source: spec `.scratch/wifi-ab-update/spec.md`, ticket 02 of the wayfinder map
(A/B slot layout and fallback).