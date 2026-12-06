# 23: Freshly flashed card ships with uninitialized u-boot env — first fw_setenv bricks boot

**What to build:** Every flashed SD card must carry a valid u-boot environment
at 0x40000, so `fw_setenv`/`fw_printenv` (and the A/B machinery built on
them) work from the very first update cycle without manual intervention.

**Blocked by:** none

**Status:** fix committed (bdcd6175df); hardware verification pending next flash

**Fix (2026-12-06):** `post-image.sh` stages a valid empty u-boot env at
0x40000 via host `mkenvimage` (enabled `BR2_PACKAGE_HOST_UBOOT_TOOLS`);
`check-image-layout.sh` verifies the region against a freshly generated
env image, so a regression fails the build. Desk-side verified: CRC
matches u-boot's check (`crc32` over `data[4:]`, stored LE at region
start — confirmed against this tree's `env_t` and the device's own
`saveenv` output); zeroed region fails the gate. Remaining: flash the
rebuilt image and run the verification checklist below.

## Finding (2026-12-06, cycle-2 rerun on a freshly flashed card)

The first update cycle on a card flashed straight from
`output/images/sdcard.img` failed at the A→B switch:

1. First boot: u-boot printed `*** Warning - bad CRC, using default
   environment` — the env region at 0x40000 (CONFIG_ENV_OFFSET) had never
   been written by the image build. The board still booted Slot A because
   the A/B bootcmd is compiled into u-boot (`mx23_chumby.h` →
   `CONFIG_EXTRA_ENV_SETTINGS`) and `ab_slot_select` self-initializes
   missing variables. The bad state was invisible.
2. `update-chumby.sh` ran `fw_setenv ab_boot_target B ...`. Userspace
   u-boot-tools reading a bad-CRC env falls back to *its own generic
   defaults*, so it saved generic defaults + the ab_* variables:
   `bootcmd=bootp; setenv bootargs root=/dev/nfs ...`.
3. Reboot: u-boot loaded the (now valid-CRC, wrong) env → NFS bootcmd →
   `Wrong Image Format for bootm / ERROR: can't get kernel image!` →
   device stuck at the u-boot prompt.
4. `S42slot-confirm` silently skipped confirmation for the same reason
   (`fw_printenv ab_unconfirmed` found nothing in generic defaults).

Why the ticket 06 drill passed: that card's env had been manually
initialized in an earlier session. This was the first cycle ever run on a
card flashed directly from the build output.

## Impact

Every freshly flashed card is one `fw_setenv` away from an unbootable
device — and the failure mode (stuck at u-boot, no Linux) is the worst
case for a remote-update mechanism. The A/B fallback cannot save it:
there is no valid env to fall back *to*.

## Recovery performed (2026-12-06)

Via serial: `env default -a` (loads the compiled-in A/B defaults) →
`saveenv` → reboot → Slot A up, `fw_printenv` reads the A/B bootcmd.
Cycle then re-run successfully (tickets 11/15/16/17/18 verified).

## Proposed fix

`post-image.sh` stages a valid env image into `sdcard.img` at offset
0x40000 after genimage:

- `mkenvimage` (already built by uboot-tools, installed to
  `$(HOST_DIR)/bin` per `uboot-tools.mk`) generates a CRC-valid env image.
- An *empty* env is sufficient: u-boot merges saved env over compiled-in
  defaults, and `ab_slot_select` initializes `ab_boot_target`/
  `ab_unconfirmed`/`ab_boot_attempts` on first run.
- Offset 0x40000 sits in the pre-partition gap (p1 starts at 1M), so a
  plain `dd` into `sdcard.img` after genimage does not disturb the
  partition table; `check-image-layout.sh` still passes.
- Add a check to `check-image-layout.sh` (or a new script): the env region
  at 0x40000 must parse as a valid u-boot env (non-zero CRC), so a future
  regression fails the build instead of shipping a bricking card.

Alternative considered: an init-script first-boot fixup — rejected, since
Linux cannot run `saveenv`; only u-boot itself can write the env reliably.

## Verification (pending fix)

- [ ] Fresh flash of rebuilt image: first boot shows no `bad CRC` warning.
- [ ] `fw_printenv` from Linux reads the A/B bootcmd (not generic defaults).
- [ ] Full update cycle A→B from the desk with zero manual steps.

Source: cycle-2 rerun session 2026-12-06; serial capture
`/tmp/chumby-serial.log`; `mx23_chumby.h` EXTRA_ENV_SETTINGS.
