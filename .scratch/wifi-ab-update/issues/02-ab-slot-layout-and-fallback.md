# 02 — A/B slot layout and fallback design

Type: grilling
Status: resolved
Blocked by: 01

## Question

Decide the concrete two-slot layout on the SD card and the fallback semantics:

- Partition geometry on a 16GB card: where u-boot (single copy at 1M, per
  current genimage template), slot A (boot-vfat + rootfs-ext4), slot B
  (boot-vfat + rootfs-ext4) live; sizes and offsets.
- How u-boot selects the slot: env var name, how the update script flips it,
  how the running system knows which slot it booted from (so it can target the
  *other* one).
- One-shot fallback: where the "try B once" marker lives (depends on ticket
  01's env-persistence finding), who clears it, and the exact reboot sequence
  when the new image fails to come up.
- What the spec promises about a partially-written slot B (interrupted dd):
  is the fallback enough, or does the transfer need a checksum/staging step?

Design inputs to settle during the grilling (folded in from closed ticket 01):

- Does `dasdgw/u-boot` persist its env across power cycles on this board
  (env in MMC vs RAM)? If not, the one-shot fallback marker must live
  somewhere u-boot can still read (e.g. a file on the boot vfat).
- Does this u-boot offer a native bootcount/fallback mechanism, or is the
  marker just a plain env var the update script sets?

## Answer

All five questions settled as recommended (developer confirmed):

1. **Geometry** (16GB card): u-boot stays in its current 16M region @1M, then
   two slots, each `boot vfat 16M + rootfs ext4 512M`:
   `u-boot | A.boot | A.rootfs | B.rootfs...` — precisely: A.boot, A.rootfs,
   B.boot, B.rootfs in sequence; the rest of the card unpartitioned
   (free space for staging/debug). Rootfs grows 200M → 512M per slot.
2. **Transfer**: streaming — `cat rootfs.ext4 | ssh root@chumby 'dd of=/dev/...'
   `. No staging file (the active rootfs has only ~83M free), one pipeline,
   interrupted streams caught before any switch.
3. **One-shot fallback** (env persists — `CONFIG_ENV_IS_IN_MMC=y` — but no
   native bootcount): update script writes the inactive slot, verifies a
   sha256, then sets `boot_slot=B` + `boot_unconfirmed=1` and reboots.
   u-boot `bootcmd` (HUSH) boots the target slot; on successful Linux boot an
   init script runs `fw_setenv boot_unconfirmed=0` (via
   `BR2_PACKAGE_UBOOT_TOOLS`). If the target never comes up, the next reboot
   sees `boot_unconfirmed=1` and u-boot flips to the other slot automatically.
4. **Slot awareness**: u-boot passes `slot=A`/`slot=B` in bootargs; scripts
   read `/proc/cmdline`.
5. **Migration**: documented one-time step — flash the new two-slot image
   once via dd/serial; from then on updates are wireless.

Design inputs confirmed from `dasdgw/u-boot` @ pinned commit:
`CONFIG_ENV_IS_IN_MMC=y` (env at offset 0x40000 survives power cycles),
no `CONFIG_BOOTCOUNT_LIMIT`, `CONFIG_HUSH_PARSER=y`, `BOOTDELAY=3`.