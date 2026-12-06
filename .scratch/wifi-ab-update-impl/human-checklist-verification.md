# Hardware verification checklist — pending tickets 11, 15, 16, 17, 18

Image to flash: `output/images/sdcard.img` (rebuilt 2026-12-06 12:22, matches
HEAD `0b8c0cce69`; verified to contain current S41wifi/S42slot-confirm and
cp437 kernel).

## 1. Flash and first boot

- [ ] Flash `output/images/sdcard.img` to an SD card, insert, power on.
- [ ] **Ticket 17 (udhcpc race):** within ~60 s of boot, the board has a DHCP
      lease with no manual intervention. Check: `ps | grep udhcpc` still
      running (not exhausted), `ip addr show wlan0` has an address.
- [ ] **Ticket 11 (rt73usb power save):** ping from the desk averages ~8–9 ms,
      not ~88 ms. (`ping -c 20 chumby.local`). PS-off is now in the kernel;
      no manual ioctl should be needed.

## 2. Ticket 15 (cp437) — one-shot manual check

`copy_boot_files` was removed (ticket 16), so vfat mounting is no longer on
the scripted path. Verify the kernel fix directly:

- [ ] `mount /dev/mmcblk0p2 /mnt` succeeds (no `codepage cp437 not found`).
      Unmount after.

## 3. Cycle 2 rerun (tickets 16, 18) — the full update from the desk

- [ ] From the desk: `CHUMBY_DEVICE=root@chumby.local ./update-chumby.sh`
      targeting the inactive slot.
- [ ] **Ticket 18:** script prints `Rootfs image verified.` (hash of the
      image-sized prefix, not the whole partition). No hash mismatch.
- [ ] **Ticket 16:** no `copy_boot_files` step runs; after the reboot the new
      slot boots its kernel from its own rootfs `/boot/`
      (`cat /proc/cmdline` shows the right `root=` and `slot=`).
- [ ] Reboot lands on the new slot, `ab_unconfirmed` cleared to 0 by
      S42slot-confirm, WiFi re-associated and SSH reachable within ~60 s —
      zero device contact throughout.

## 4. Record results

Update the Status lines of tickets 11, 15, 16, 17, 18 to resolved with the
date and observed values (ping RTT, lease time, verification output). Any
failure: file a new ticket rather than papering over (ticket 06's rule).
