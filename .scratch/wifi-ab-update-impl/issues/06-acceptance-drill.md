# 06: End-to-end acceptance drill

**What to build:** The spec's acceptance bar — *no touching the device* —
verified on hardware and recorded. This ticket runs the manual on-hardware
checklist and captures the results; "done" means demonstrated, not merged.

**Blocked by:** 01, 02, 03, 04, 05

**Status:** resolved

- [x] Cold boot → automatic WiFi association → `ssh root@chumby.local` from
      the desk, no cable (2026-12-05, see Results)
- [x] Full update cycle from the desk: build → script → explicit success
      marker (`Update complete!`) → reconnect check → device up on the new
      Slot — with zero device contact throughout (2026-12-06, twice — see
      Session 2026-12-06 (drill), below). The spec's `UPDATE OK` marker was
      superseded by desk-side verification; see ticket 05's correction note.
- [x] One-shot fallback drill: deliberately corrupt the inactive Slot, reboot,
      observe automatic return to the previous Slot (2026-12-05, see Results)
- [x] Hang drill: trigger a hung boot, observe watchdog reset and recovery
      (2026-12-05, see Results)
- [x] Results recorded against each acceptance criterion; any failure filed
      back as a new ticket rather than papered over (one failure found and
      filed: ticket 22, fixed and re-verified in the same session)

## Notes

This ticket requires physical hardware access and manual testing on a real
Chumby One device. All prerequisite tickets (01-05) are resolved and merged
into the `wifi-ab-update` branch. The implementation is complete and ready
for on-hardware verification.

**To perform the acceptance drill:**
1. Flash the built `sdcard.img` to an SD card
2. Insert into Chumby One and power on
3. Verify WiFi association and SSH access from desk
4. Run the update script and verify the full cycle
5. Test fallback scenarios by corrupting slots
6. Record results against each criterion

Any failures discovered should be filed as new tickets rather than blocking
this one.

## Results (2026-12-05, serial-only access)

**One-shot fallback drill — PASS.** Slot B's `/boot/zImage` renamed away,
`ab_boot_target=B ab_unconfirmed=1 ab_boot_attempts=0` armed via
`fw_setenv`. Three u-boot runs each incremented the counter (persisted by
`saveenv`); the third printed `A/B: boot attempts exceeded, falling back`,
flipped to Slot A, and Linux came up with `slot=A` in bootargs. Final env:
`ab_boot_target=A ab_unconfirmed=0 ab_boot_attempts=0`.

**Confirmation path — PASS.** Slot B's zImage restored; booted B with
`ab_unconfirmed=1`; `S42slot-confirm` cleared the marker on the successful
boot (`unconfirmed 1→0`) and the device stayed on B. Switched back to A.

**Caveats / findings filed:**
- Between failed boots the resets were issued manually from the u-boot
  prompt — the hardware watchdog is not armed on this image (no init script
  starts `/sbin/watchdog`), so a real zero-touch hang/recovery path is
  untested. Filed as ticket 08.
- First drill attempt failed because `S42slot-confirm` also runs during
  shutdown (`rcK` executes every `S??*` script with `stop`) and cleared the
  unconfirmed marker. Fixed with a `start`-only guard; filed as ticket 07.

**WiFi + SSH from desk — PASS.** After fixing ticket 10 (CHANGEME check
matched comments), the board associated with the home WiFi automatically on
boot, took DHCP (192.168.0.227), pinged the internet, and answered
`ssh root@chumby.local` from the desk (mDNS works; password auth — no host
key installed yet).

**Hang drill — PASS.** With the watchdog daemon running (ticket 09),
`kill -9` on the daemon left the WDT armed (kernel logged "watchdog did not
stop!"); the SoC reset ~19 s later, u-boot booted Slot A, and the daemon
came back up automatically. The counter-driven *flip* to the other Slot was
already demonstrated by the fallback drill above; this drill proved the
reset-and-recover leg.

**Not yet drilled:** the full update cycle from the desk (build → script →
`UPDATE OK` → reconnect → device up on the new Slot).

## Session 2026-12-06 (drill)

**Full update cycle — PASS (twice, zero device contact).**

Cycle 1: device was on Slot B; script streamed the 200 MB rootfs to
Slot A over WiFi ssh (~4 min), sha256-verified before switching, set
`ab_boot_target=A ab_unconfirmed=1`, rebooted. Device came back on
Slot A (`root=/dev/mmcblk0p3 slot=A`), `ab_unconfirmed` cleared to 0
by S42slot-confirm, WiFi associated and `ssh root@chumby.local` with
key auth answered from the desk. Serial cable was connected as a
rescue path but never used.

Cycle 2 (after the ticket 22 fix, below): streamed to Slot B, rebooted,
`root=/dev/mmcblk0p6 slot=B`, `ab_unconfirmed=0`, WiFi + SSH up.

**Failure found and filed: ticket 22.** Post-boot verification of
cycle 1 found the userspace `watchdog` daemon absent: the
rootfs-overlay `S40watchdog` script was committed without the
executable bit, so rcS's `$i start` died with exit 126 on every boot
and the WDT was never armed — the hang-recovery path was silently
dead. (The earlier hang drill had passed with the daemon started
manually.) Fixed by committing the mode change, rebuilding, and
re-running the update cycle: cycle 2's boot started the daemon
automatically (fd 4 → /dev/watchdog0, petting every 10 s).

**Note on the device clock:** it boots to the epoch (1970) — no RTC
battery/NTP sync on this image. Harmless for the drill, but anything
mtime-based on the device is unreliable; worth a future ticket if it
matters (e.g. log timestamps).

**Observation, not filed:** raw reads of the running rootfs partition
are not byte-stable between reads (ext4 metadata churn on a rw mount),
so "partition hash == image hash" is only a valid check before the
first mount after a flash — which is exactly where the update script
performs it. No I/O errors, no unexpected writers found; filesystem
behaves normally.

**Hang drill re-run — PASS (2026-12-06).** The earlier hang drill had
passed with the daemon started manually; on the pre-fix image the
daemon never auto-started, so the armed-WDT path was untested end to
end. After the ticket 22 fix: `kill -9` on the auto-started daemon
left the WDT armed (no magic close), the SoC reset ~19 s later, u-boot
booted Slot B (`root=/dev/mmcblk0p6 slot=B`, env intact), and the
watchdog daemon came back up automatically (new PID). WiFi took ~60 s
of uptime to re-associate this time (slower than the ~35 s of the
first boot — udhcpc/WiFi variability, ticket 17 territory, but it
recovered without intervention, which is the acceptance bar).

**Drill complete:** every checklist item demonstrated on hardware;
the one failure found (ticket 22) was fixed and re-verified in the
same session.

## Session 2026-12-06 (pre-drill fixes)

- WiFi slowness diagnosed before attempting the cycle: 802.11 power save on
  by default because `rt73usb` never clears `WIPHY_FLAG_PS_ON_BY_DEFAULT`
  (every sibling rt2x00 driver does). Measured ping RTT host→board: avg
  88 ms with PS on vs 8.7 ms with PS off. Kernel patch 0018 + ticket 11.
- Update-size premise corrected: rootfs image is 200 MB, so a full cycle is
  ≈ 5 min at current ssh-pipe speed, not ≈ 20.
- Pre-drill review of `update-chumby.sh` found two fatal bugs (arithmetic
  syntax error in verify_rootfs; concatenated-stdin corruption in
  copy_boot_files) — filed as ticket 12, fixed in tree.
- The remaining update-cycle item will be run against the rebuilt image
  (kernel patch 0018 + all overlay fixes); PS-off on the live board is only
  via a manual helper until that image is flashed.

Source: spec `.scratch/wifi-ab-update/spec.md`, Testing Decisions (seam 3).