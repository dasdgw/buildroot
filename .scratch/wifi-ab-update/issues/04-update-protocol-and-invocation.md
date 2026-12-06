# 04 — Update protocol and invocation spec

Type: grilling
Status: resolved
Blocked by: 02, 03

## Question

Decide the end-to-end update protocol and the shape of the desk-side script:

- Transfer: `scp` the built `rootfs.ext4` (+ boot files) to the device;
  `dd` into the inactive slot; where the staging file lives on the device and
  when it's cleaned up.
- Activation: the command that flips the slot and reboots; what the device
  prints/does so the developer *knows* it succeeded without touching it
  (serial console off, so: SSH exit status, a marker file, or a beep?).
- Addressing: the one canonical way the script finds the device (mDNS
  `chumby.local` preferred, static IP fallback — per ticket 03's finding).
- Script shape: inputs (image paths), preconditions it checks (device up,
  correct slot inactive, not already updating), failure messages.
- Spec boundary: what the written spec hands off to the implementation effort
  (genimage two-slot changes, u-boot env defaults, the make-target nicety).

## Answer

All six questions settled as recommended (developer confirmed):

1. **Success signal**: remote script streams progress and prints `UPDATE OK`
   before rebooting; the desk script treats disconnect-after-`UPDATE OK` as
   success, then waits ~60s and reconnects to verify `/proc/cmdline` shows the
   new slot — the reconnect check is what actually proves the new slot boots.
2. **Transfer**: `rootfs.ext4` streamed via `dd` into the inactive rootfs
   partition, sha256-verified against the built image; `zImage` + `.dtb`
   copied into the inactive boot vfat (mount, cp, verify after). Both
   verified before the env switch.
3. **Preconditions**: refuse when device unreachable, `/proc/cmdline` slot
   unreadable, `/run/ab-update.lock` exists (concurrency guard), or the target
   rootfs partition is mounted.
4. **Hang hole — closed with watchdog + attempt counter**: i.MX23 hardware
   watchdog enabled in the kernel so a hung Linux resets the hardware; u-boot
   bootcmd keeps an attempt counter (`boot_unconfirmed=1` → boot target, bump
   to 2; `≥2` → flip to the other slot and clear). Hangs become resets,
   resets become fallback — "no touching the device" holds even for hung
   first boots. (Chosen over documenting a power-cycle caveat and over
   enabling u-boot's generic bootcount framework.)
5. **Script shape**: one bash script, `support/update-chumby.sh`, defaulting
   to `output/images/rootfs.ext4`, `zImage`, `imx23-chumby.dtb`, running
   against `root@chumby.local`. No make target yet — future nicety.
6. **Spec depth**: concrete implementation sketch — defconfig additions
   (wpa_supplicant, avahi, u-boot-tools, watchdog), genimage two-slot config,
   u-boot bootcmd logic, init script for slot confirmation + WiFi
   auto-association.