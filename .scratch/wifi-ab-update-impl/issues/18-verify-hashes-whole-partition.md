# 18: verify_rootfs hashes the whole partition, never the image

**What to build:** `update-chumby.sh` must be able to tell whether the
rootfs image landed intact on the inactive slot.

**Blocked by:** none

**Status:** resolved (hardware-verified 2026-12-06, cycle-2 rerun on freshly flashed card)

## Finding (2026-12-06)

Cycle 2 (A → B) streamed the 200 MB rootfs to p6, then died:

```
Rootfs image verification failed: local=3560a5ec... remote=d7655749...
```

Two separate defects made this happen:

1. **`verify_rootfs` hashed the entire 512 MB partition**
   (`sha256sum /dev/mmcblk0p6`), while `local_sha` is the hash of the
   200 MB image file. The two can never match — the remaining 312 MB of
   the partition holds old data. This is the first drill run that ever
   reached `verify_rootfs` (earlier runs died at `copy_boot_files`,
   ticket 16), which is why it went unnoticed.

2. **`stream_rootfs` hid all errors** (`2>/dev/null`, no `|| die`). A
   failed ssh/dd would print "Rootfs image streamed." and continue.
   Not the cause this time — the transfer was in fact complete — but
   it removed the only safety net.

Proof the transfer itself was fine: the last 1 MiB of the written
region hashed identically to the source image, and mounting p6 showed
the new rootfs complete (`/root/.ssh/authorized_keys`, fixed S41wifi,
`/boot/zImage` + dtb all present).

## Gotcha for manual checks

Mounting an ext4 partition **rewrites its superblock** (mount count,
timestamps), so a post-mount byte comparison of the first MiB will
disagree with the pristine image even when the write was perfect.
Verify by hashing the image-sized prefix, before any mount.

## Fix

- `verify_rootfs` now hashes exactly `stat -c %s` bytes of the target
  partition (`dd bs=1M count=<image MiB> | sha256sum`).
- `stream_rootfs` no longer hides ssh/dd errors and dies on failure.

## Verification

Pending: clean end-to-end cycle 2 rerun must print
`Rootfs image verified.`