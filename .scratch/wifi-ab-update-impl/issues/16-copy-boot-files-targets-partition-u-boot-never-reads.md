# 16: copy_boot_files targets vfat partitions u-boot never reads

**What to build:** `update-chumby.sh` must leave the inactive slot with a
kernel and dtb that u-boot can actually load.

**Blocked by:** none

**Status:** resolved (hardware-verified 2026-12-06, cycle-2 rerun on freshly flashed card)

## Finding (2026-12-06)

`update-chumby.sh` copies `zImage` + dtb into the inactive slot's **vfat**
boot partition (p2 for A, p5 for B) via `copy_boot_files`. But u-boot's
boot path never reads those partitions:

- `ab_slot_select` sets `mmcpart=3` (A) or `6` (B) — the **ext4 rootfs**
- `loadzimage` = `ext4load mmc ${mmcdev}:${mmcpart} ${loadaddr} ${zimage}`
  with `zimage=/boot/zImage`
- `loadfdt` likewise loads `/boot/imx23-chumby.dtb` from the same ext4

So the kernel and dtb must live in `/boot/` **on the rootfs partition**.
Buildroot already puts them there: `output/target/boot/` contains
`zImage` + `imx23-chumby.dtb`, and `rootfs.ext2` carries them — streaming
the rootfs image updates the kernel automatically.

`copy_boot_files` was therefore both **redundant** and **broken**: it
mounted the vfat partition, which fails on any kernel without
`CONFIG_NLS_CODEPAGE_437` (ticket 15), and even with cp437 it wrote to
files u-boot ignores.

## Fix

- Removed `copy_boot_files` and its call from `main()`.
- Rewrote `verify_boot_contents` to mount the inactive slot's **rootfs**
  partition (p3/p6) and check `/boot/zImage` + `/boot/imx23-chumby.dtb`
  exist there — a guard against building an image without kernel files
  in the rootfs.

## Verification

Pending: cycle 2 (A → B) must complete end-to-end and B must boot the
new kernel from its own rootfs `/boot/`.