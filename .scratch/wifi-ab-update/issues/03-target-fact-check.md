# 03 — Target fact check: rootfs writability, WiFi, reachability

Type: task
Status: resolved

## Question

Verify on the actual running device (checklist the human can run, or via the
existing serial path if reachable):

1. `mount` output — is the rootfs read-write or read-only? (Charting assumed
   rw; defconfig shows no read-only flags, but the target may differ.)
2. Is the WiFi (libertas/88W8686) up and associated with the bench AP?
3. Is SSH (dropbear/openssh) reachable from the dev machine today, and at what
   address? Does the router support mDNS so `chumby.local` resolves?
4. Free space / current partition table on the 16GB card (`sfdisk -l`,
   `df -h`) — confirms the layout ticket 02 designs against reality.

Record the answers here; ticket 02 and the spec depend on them.

## Comments

### 2026 session — partial answers from dev machine

- **Rootfs is read-write**: `/dev/root on / type ext4 (rw,relatime)`. The
  charting assumption is confirmed; no remount step needed in the update flow.
- `sfdisk` is not present on the target (BusyBox build without it). Partition
  table facts must come from `/proc/partitions` and `df -h` instead — noted
  for whoever runs the rest of the checklist, and for the spec (the update
  script must not assume sfdisk on target).
- Still open: WiFi association state, how the shell was reached (SSH vs
  serial — determines whether SSH reachability is already proven), and
  partition sizes via `/proc/partitions`.

### 2026 session — remaining facts collected

- **Shell is over serial**, not SSH. Dropbear *is* in the image
  (`BR2_PACKAGE_DROPBEAR=y`), so the SSH server exists — it just has no
  network to listen on yet.
- **Partition table** (from `/proc/partitions`, 16GB card):
  - p1: 16M — u-boot (offset 1M per genimage template)
  - p2: 16M — boot vfat (zImage + dtb)
  - p3: 200M — rootfs ext4, 91.3M used, 82.9M free
  - ~15.7GB total on card: enormous headroom for two slots + staging.
- **WiFi is NOT up and cannot be brought up on the current image.** Findings:
  - Kernel side is ready: `libertas_sdio.ko`, `mac80211.ko`, `cfg80211.ko`
    all present in `/lib/modules/6.6.143-ARCH`, and `kmod` tools are in the
    image, so `modprobe libertas_sdio` will load.
  - **Firmware is missing**: the mainline libertas driver requests
    `libertas/sd8686_v9.bin` + `libertas/sd8686_v9_helper.bin` (or the v8
    pair) via request_firmware; `/lib/firmware/` only contains Ralink blobs.
    Source found: Fedora/Rocky `libertas-sd8686-firmware` package (xz'd
    blobs, LICENCE.Marvell), also mirrored on GitHub.
  - **Userspace is missing**: no `wpa_supplicant`, no `udhcpc`, no `iw`.
    Nothing in the image can associate to an AP or get an address.
- Consequence: the map's core premise (update over WiFi from running Linux)
  has an unmet prerequisite — wireless bring-up. Spun off as ticket 05.

## Answer

Rootfs is rw; partition layout confirmed (16M/16M/200M on a 16GB card);
access today is serial with dropbear present but no network. WiFi bring-up
(firmware + supplicant + DHCP client) is a prerequisite gap, now ticket 05.