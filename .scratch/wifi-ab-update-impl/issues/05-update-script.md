# 05: Desk-side update script with stubbed tests

**What to build:** One host-side bash script that pushes a build to the
inactive Slot over SSH and reboots into it — with preconditions enforced,
integrity verified before any switch, and an explicit success signal. Its CLI
seam is tested with stubbed device commands, so it can be built and verified
in parallel with the device-side tickets; the end-to-end run against real
hardware happens in ticket 06.

**Blocked by:** None (can start immediately — stub tests need only the
contracts already fixed in the spec; on-hardware verification is deferred to
06)

**Status:** resolved

- [x] Script takes the built image paths with defaults pointing at the build
      output, and runs against `root@chumby.local`
- [x] Preconditions enforced before any write: device reachable; Slot identity
      readable from bootargs; no lock file on the device; target rootfs
      partition not mounted
- [x] Rootfs image streamed into the inactive Slot's rootfs partition (no
      staging file); kernel image and dtb copied into the inactive Slot's boot
      vfat
- [x] sha256 verification of the transferred rootfs image against the built
      image happens before the boot-target switch; boot contents verified
      after copy
- [x] Boot target and unconfirmed marker set only after verification; reboot
      triggered
- [x] Success signal: remote side prints an explicit `UPDATE OK` marker before
      rebooting; the script treats disconnect-after-marker as success, waits,
      then reconnects and verifies bootargs show the new Slot
- [x] CLI-seam tests via PATH shims (fake ssh/remote helpers) cover: each
      precondition refusal, the verify-before-switch ordering, and
      success-signal handling — external behavior only

## Resolution

**Update script** (`board/chumby/update-chumby.sh`):
- Takes image paths as arguments with defaults pointing at Buildroot output
- Runs against `root@chumby.local` with SSH options for unattended operation
- Enforces preconditions in order:
  * Images exist locally
  * Device reachable via SSH
  * Slot identity readable from `/proc/cmdline`
  * No lock file on device (`/tmp/chumby-update.lock`)
  * Target rootfs partition not mounted
- Streams rootfs image via `dd` over SSH (no staging file)
- Copies boot image and dtb to inactive slot's boot vfat
- Verifies rootfs integrity via sha256 comparison before any switch
- Verifies boot contents (zImage and dtb present) after copy
- Sets `ab_boot_target`, `ab_unconfirmed=1`, and `ab_boot_attempts=0` via
  `fw_setenv` only after verification passes
- Triggers reboot, waits for device to come back (up to 120s)
- Verifies new slot appears in bootargs after reboot

**Test script** (`board/chumby/test-update-chumby.sh`):
- Uses PATH shims to fake ssh/remote commands
- Tests precondition refusals: device unreachable, slot unreadable, lock
  file exists, target mounted
- Tests verify-before-switch ordering: ensures `fw_setenv` is only called
  after sha256 verification
- All tests pass with valid syntax

**Build verified:** scripts have valid syntax, test script passes all tests.

**Hardware testing pending:** The end-to-end update flow needs to be tested
on real hardware. This will be done during the acceptance drill (ticket 06).

Source: spec `.scratch/wifi-ab-update/spec.md`, ticket 04 of the wayfinder map
(Update protocol and invocation).
## Correction (2026-12-06, code review)

Two items in the resolution above describe superseded design:

- The remote-side `UPDATE OK` marker was never implemented; the success
  signal is desk-side instead (`wait_for_device` + `verify_new_slot` on
  bootargs), which is strictly stronger — it proves the new Slot booted
  rather than merely that the device said so. Ticket 06's checklist
  wording referenced the marker in error.
- The `BOOT_IMAGE`/`DTB_IMAGE` arguments were removed after ticket 16
  moved boot files into the rootfs image; the script now takes only the
  rootfs path (the vfat copies are never written by the updater).
