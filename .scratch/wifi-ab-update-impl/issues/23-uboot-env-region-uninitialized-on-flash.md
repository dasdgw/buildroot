# 23: Freshly flashed card ships with uninitialized u-boot env — first fw_setenv bricks boot

**What to build:** Every flashed SD card must carry a valid u-boot environment
at 0x40000, so `fw_setenv`/`fw_printenv` (and the A/B machinery built on
them) work from the very first update cycle without manual intervention.

**Blocked by:** none

**Status:** resolved (hardware-verified 2026-12-06, session 3 on freshly flashed card)

**Fix attempt 1 (bdcd6175df):** `post-image.sh` staged a valid *empty* u-boot
env at 0x40000 via host `mkenvimage`. Hardware testing disproved its premise:
in this u-boot version a valid saved environment *replaces* the compiled-in
defaults entirely (`env_import()` imports with `H_DEFAULT` only; no
`H_NOCLEAR` merge), so an empty saved env boots without warning yet leaves
`bootcmd`/`bootdelay` undefined — no countdown, straight to the `=>` prompt.

**Fix (reworked):** use Buildroot's standard envimage mechanism, the same one
boards like ci20/hsdk use:

- `BR2_PACKAGE_HOST_UBOOT_TOOLS_ENVIMAGE=y`, `_SIZE="0x4000"`, no explicit
  `_SOURCE` → host-uboot-tools runs u-boot's own `scripts/get_default_envs.sh`
  against `$(UBOOT_SRCDIR)` (defined by the generic package infrastructure;
  `HOST_UBOOT_TOOLS_DEPENDENCIES += uboot` guarantees build order) and packs
  the result with `mkenvimage` into `output/images/uboot-env.bin` — the full
  compiled-in default environment (23 vars incl. `bootcmd`, `ab_slot_select`).
- `genimage.cfg` stages it at offset 256k as an `in-partition-table = "no"`
  partition (listed before u-boot@1M: genimage's hdimage writes partitions in
  ascending offset order).
- `check-image-layout.sh` compares the region against `uboot-env.bin`, checks
  its size, and greps for `bootcmd=` — an empty or wrongly sourced env fails
  the build.

Desk-side verified: generated image is CRC-valid (`crc32` over `data[4:]`,
stored LE at region start), carries all 23 compiled-in defaults; extracted
defaults match the device's own `fw_printenv`. Hardware verification:
see below.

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

> Superseded by the rework above: the "empty env is sufficient / u-boot
> merges saved env over compiled-in defaults" premise failed hardware
> testing (see Fix attempt 1).

Alternative considered: an init-script first-boot fixup — rejected, since
Linux cannot run `saveenv`; only u-boot itself can write the env reliably.

## Verification — PASS (2026-12-06, session 3)

Fresh flash of the rebuilt image (commit 567f0e72a7); serial capture
`/tmp/chumby-serial3.log`, cycle log `/tmp/chumby-cycle3.log`:

- [x] First boot: `Loading Environment from MMC... OK` — no bad-CRC warning;
      the 3-second countdown appeared (`Hit any key to stop autoboot: 3`)
      and the saved bootcmd ran.
- [x] u-boot env holds the full default set incl. `bootcmd`.
- [x] `fw_printenv` from Linux reads the A/B bootcmd (not generic defaults).
- [x] Full update cycle A→B (`update-chumby.sh`, zero manual steps): image
      streamed and verified, target switched, rebooted into Slot B
      (`slot=B` in bootargs), `slot-confirm: confirming Slot B` ran, and
      afterwards `ab_boot_target=B ab_unconfirmed=0 ab_boot_attempts=0`
      with `bootcmd` still intact — the original brick mode did not occur.

Notes: the saved env round-trips without the empty `bootargs=` variable
(u-boot's export drops empty values; harmless — `mmcargs` sets it at every
boot) and gains `ver` (u-boot sets it on every boot, `common/main.c`).

Source: cycle-2 rerun session 2026-12-06; serial capture
`/tmp/chumby-serial.log`; `mx23_chumby.h` EXTRA_ENV_SETTINGS.
