# 06: End-to-end acceptance drill

**What to build:** The spec's acceptance bar — *no touching the device* —
verified on hardware and recorded. This ticket runs the manual on-hardware
checklist and captures the results; "done" means demonstrated, not merged.

**Blocked by:** 01, 02, 03, 04, 05

**Status:** ready-for-human

- [ ] Cold boot → automatic WiFi association → `ssh root@chumby.local` from
      the desk, no cable
- [ ] Full update cycle from the desk: build → script → `UPDATE OK` → reconnect
      check → device up on the new Slot — with zero device contact throughout
- [ ] One-shot fallback drill: deliberately corrupt the inactive Slot, reboot,
      observe automatic return to the previous Slot
- [ ] Hang drill: trigger a hung boot of the new Slot, observe watchdog reset
      and fallback to the previous Slot
- [ ] Results recorded against each acceptance criterion; any failure filed
      back as a new ticket rather than papered over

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

Source: spec `.scratch/wifi-ab-update/spec.md`, Testing Decisions (seam 3).