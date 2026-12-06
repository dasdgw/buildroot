# 15: vfat boot partitions unmountable — CONFIG_NLS_CODEPAGE_437 not set

**What to build:** Any running slot must be able to mount the *other*
slot's vfat boot partition, because `update-chumby.sh` copies `zImage`
and the dtb through a mounted vfat.

**Blocked by:** none

**Status:** resolved (hardware-verified 2026-12-06, cycle-2 rerun on freshly flashed card)

## Finding (2026-12-06)

First live drill run that got past rootfs streaming (ticket 12 fixes
working) failed at `copy_boot_files`:

```
mount: mounting /dev/mmcblk0p2 on /tmp/boot-mount failed: Invalid argument
FAT-fs (mmcblk0p2): codepage cp437 not found
```

`board/chumby/chumby.kernel.config` sets `CONFIG_VFAT_FS=y` but never
enables any FAT codepage. cp437 is the FAT default, so every vfat mount
fails with EINVAL — on **every** slot, old kernel or new (the freshly
built kernel has the same gap; verified in
`output/build/linux-custom/.config`).

No mount-option workaround exists: `codepage=iso8859-1`,
`iocharset=iso8859-1`, `codepage=850` all fail identically (tested live
on Slot B).

## Why this was latent

Every earlier script run died *before* `copy_boot_files` (ticket 12
bugs), so the vfat path had never executed on hardware. The drill's
value is exactly this: the failure only surfaced once the earlier
blockers were removed.

## Impact

The A/B update mechanism cannot refresh boot images between slots —
rootfs-only updates would leave a stale kernel/dtb behind, and a
slot-selection fallback could boot a mismatched pair.

## Fix

- `CONFIG_NLS_CODEPAGE_437=y` added to `board/chumby/chumby.kernel.config`
  (next to the existing NLS entries, with a comment).
- Kernel rebuild in progress; `zImage`/`imx23-chumby.dtb` regenerated.

## Bootstrap note (chicken-and-egg)

The new kernel lands on a vfat partition that only the *new* kernel can
mount. For this one transition, use u-boot as the bridge (it has
`CMD_FAT=y` and `CMD_EXT4=y`):

1. Stage the new `zImage`/`dtb` on the ext4 rootfs of the running slot
   (ext4 mounts fine).
2. Reboot into u-boot, interrupt autoboot.
3. `ext4load mmc 0:3 ${loadaddr} /boot-staging/zImage` then
   `fatwrite mmc 0:2 ${loadaddr} zImage ${filesize}` (same for the dtb).

After one slot carries the cp437 kernel, the scripted path works and no
further manual steps are needed.