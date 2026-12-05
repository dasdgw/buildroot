# 02: Two-slot image build with layout contract check

**What to build:** `make` produces an SD image carrying two complete Slots —
each a boot vfat plus a rootfs ext4 pair — at the settled geometry, and a
check script verifies that contract against the built image. The device boots
from Slot A on a freshly written card.

**Blocked by:** None (can start immediately)

**Status:** resolved

- [x] Image layout: u-boot region (existing, at 1M) | Slot A boot vfat 16M |
      Slot A rootfs ext4 512M | Slot B boot vfat 16M | Slot B rootfs ext4
      512M | remainder unpartitioned
- [x] The chumby genimage configuration becomes two-slot (the single-slot
      template is replaced, not kept alongside)
- [x] A check script run against the built image verifies partition offsets,
      sizes, and types, and that each Slot's boot vfat contains the kernel
      image and dtb
- [x] The check script fails the build (or reports loudly) when the contract
      is violated
- [x] The one-time migration step is documented: the first two-slot card is
      flashed once via dd; everything after is wireless

## Resolution

Branch `wifi-ab/02-two-slot-image-build`, merged into `wifi-ab-update`:

- `board/chumby/genimage.cfg` — static two-Slot layout (replaces the mxs
  template for chumby; the shared mxs template stays for the other
  Freescale boards). Slot B rootfs lives in the extended-partition chain
  (logical p5/p6); genimage 13 handles the EBR chain itself.
- `board/chumby/check-image-layout.sh` — verifies offsets/sizes/types,
  the EBR chain, the u-boot region against u-boot.sd, and zImage+dtb in
  each Slot's boot vfat (via mtools `mdir`). Exits non-zero on violation;
  positive and negative cases tested against real build outputs.
- `board/chumby/post-image.sh` — runs genimage then the check; wired in
  via `BR2_ROOTFS_POST_IMAGE_SCRIPT` in `configs/chumby_defconfig`, so a
  layout regression fails `make`.
- Migration note in the genimage.cfg header.

Boot-from-Slot-A on a fresh card: u-boot's existing env
(`mmcpart=3`, `zimage=/boot/zImage`, `fdt_file=/boot/imx23-chumby.dtb`)
reads the kernel from partition 3, which is Slot A's rootfs in the new
layout, and `BR2_LINUX_KERNEL_INSTALL_TARGET=y` puts zImage+dtb there.
No u-boot change needed for ticket 02; slot selection is ticket 03.

Side fix on the integration branch: `f617382402` had put comment lines
inside a backslash-continued `define` in `package/ifupdown-scripts/
ifupdown-scripts.mk`, breaking make's line continuation and the build
(verified with a minimal repro); moved the comment above the define.

Source: spec `.scratch/wifi-ab-update/spec.md`, ticket 02 of the wayfinder map
(A/B slot layout and fallback).