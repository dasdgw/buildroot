# Spec: card-swap-free A/B update for the Chumby One

Status: resolved — implemented and hardware-verified in
`.scratch/wifi-ab-update-impl/` (acceptance drill: cold boot → WiFi
association → SSH from the desk, A/B update with slot confirmation).

Source: wayfinder map `.scratch/wifi-ab-update/map.md` — every decision below
was settled in its ticket; this spec is the handoff document.

## Problem Statement

Updating the Chumby One today means: build, remove the SD card, write a new
`sdcard.img` to it, replug, repower. Every iteration of the dev loop costs a
card swap and a hands-on device visit, and a bad build bricks the boot path
until the next card is written. There is no way to get a new image onto the
device from a desk.

## Solution

A minimal A/B update mechanism over WiFi from the *running* Linux system. The
SD card holds two **Slots** — each a boot-vfat plus a rootfs-ext4 pair — and
the device always keeps one good Slot while the other is being updated. From
the developer's desk: one script pushes the new build to the inactive Slot
over SSH, verifies it, flips the boot target, and reboots. The device comes
back up associated to WiFi and reachable at `chumby.local` with no one
touching it. If the new Slot fails to boot, **One-shot fallback** returns the
device to the previous Slot automatically — including when the failure is a
hang, recovered by the hardware watchdog.

Acceptance bar: *no touching the device* — no SD swap, no serial cable, no
button press — for the entire update cycle.

## User Stories

1. As a developer, I want to push a new build to the device over WiFi from my
   desk, so that I never swap SD cards or touch the device during iteration.
2. As a developer, I want the device addressed by a stable name
   (`chumby.local`), so that my update script needs no per-device configuration.
3. As a developer, I want the device to associate to WiFi automatically on
   every boot, so that it comes back reachable after any reboot without my
   intervention.
4. As a developer, I want kernel and rootfs updated together as one Slot, so
   that a rolled-back Slot is always a coherent system (my out-of-tree kernel
   patches and dtb changes ride along with rootfs changes).
5. As a developer, I want the update script to verify image integrity
   (sha256) *before* the boot target is switched, so that a corrupt transfer
   can never make the device unbootable.
6. As a developer, I want a broken new Slot to fall back to the previous Slot
   automatically on the next boot (One-shot fallback), so that a bad build
   costs me nothing but a rerun.
7. As a developer, I want a *hung* first boot of the new Slot to be recovered
   without me — hardware watchdog reset plus a boot-attempt counter in u-boot —
   so that "no touching the device" holds even for kernel hangs, not just for
   clean boot failures.
8. As a developer, I want to know an update succeeded without looking at the
   device: the script streams progress, prints an explicit success marker, and
   reconnects afterwards to confirm the new Slot actually booted.
9. As a developer, I want the update script to refuse to run when its
   preconditions are not met (device unreachable, target Slot ambiguous, a
   concurrent update in progress, target partition mounted), so that I can't
   corrupt the device by accident.
10. As a developer, I want concurrent update attempts to be impossible
    (a lock file on the device), so that two scripts can't corrupt each other.
11. As a developer, I want the running system to know which Slot it booted
    from (exposed in the kernel command line), so that the update script can
    always target the *other* Slot without guessing.
12. As a developer, I want the boot-target and fallback state to survive power
    cycles (u-boot env on the card), so that unplugging the device mid-cycle
    doesn't lose the update state.
13. As a developer, I want a documented one-time migration from the current
    single-slot image (one dd), so that I know exactly how the first
    two-slot card gets made and that everything after it is wireless.
14. As a developer, I want a static-IP fallback documented for the case where
    my desk can't resolve `.local`, so that the mechanism never depends on
    mDNS alone.
15. As a maintainer, I want the built image's partition contract checked after
    every build (layout, sizes, per-Slot boot contents), so that a genimage
    regression is caught at build time, not on hardware.
16. As a maintainer, I want the u-boot/Linux-side behaviors (WiFi association,
    Slot confirmation, fallback drill) covered by an explicit on-hardware
    acceptance checklist, so that each release is verified the same way.
17. As a maintainer, I want this spec to carry the concrete implementation
    sketch (config symbols, bootcmd logic, script behavior), so that the
    handoff to implementation is actionable without re-deriving decisions.
18. As a maintainer, I want free card space left unpartitioned, so that there
    is room for staging, debugging, and growth without repartitioning.
19. As a developer, I want SSH access (already in the image) to keep working
    after every update, so that the desk workflow is stable across Slots.
20. As a developer, I want memory headroom on the 64M-RAM device watched
    during implementation, with a documented first-candidate to drop (avahi)
    if the additions don't fit, so that the mechanism degrades gracefully
    rather than OOMing.

## Implementation Decisions

All settled in the wayfinder tickets; recorded here as the handoff.

### Storage layout (ticket: A/B slot layout and fallback)

- 16GB card, layout: u-boot (existing 16M region at 1M) | Slot A boot vfat
  (16M) | Slot A rootfs ext4 (512M) | Slot B boot vfat (16M) | Slot B rootfs
  ext4 (512M) | remainder unpartitioned (staging/debug headroom).
- Rootfs grows from 200M to 512M per Slot.
- The genimage configuration for the chumby board becomes two-slot; the
  existing single-slot template is replaced, not kept alongside.
- Migration: the first two-slot card is made by flashing the new image once
  via dd (or serial); documented as a one-time step in the spec's runbook.

### Transfer (tickets: A/B slot layout, Update protocol)

- Streaming transfer, no staging file: the rootfs image is piped over SSH
  straight into the inactive Slot's rootfs partition with `dd`. The active
  rootfs has only ~83M free, so any stage-then-copy scheme would not fit.
- Kernel image and dtb are copied into the inactive Slot's boot vfat (mounted
  temporarily).
- sha256 verification of the transferred rootfs image against the built image
  happens *before* any boot-target switch; boot-partition contents are
  verified after copy.

### Slot selection and One-shot fallback (ticket: A/B slot layout and fallback)

- u-boot env persists across power cycles on this board
  (`CONFIG_ENV_IS_IN_MMC=y` in the `dasdgw/u-boot` fork, env region at offset
  0x40000) — verified against the pinned fork commit.
- The fork has no native bootcount framework (`CONFIG_BOOTCOUNT_LIMIT` unset),
  so the fallback is built from env vars plus HUSH logic in the boot command
  (`CONFIG_HUSH_PARSER=y` is available):
  - The update script sets the boot target to the newly written Slot and an
    unconfirmed-boot marker.
  - On successful boot, Linux performs **Slot confirmation**: an init script
    clears the unconfirmed marker via `fw_setenv` (u-boot tools package).
  - The boot command keeps an attempt counter: while the unconfirmed marker
    is set, each boot of the target Slot bumps the counter; past the limit the
    boot command flips to the other Slot and clears the marker.
- Hang protection: the i.MX23 hardware watchdog is enabled in the kernel so a
  hung Linux resets the SoC; the watchdog must be petted by a userspace
  mechanism while Linux is healthy. Combined with the attempt counter, a hung
  first boot becomes: reset → counter trips → fallback Slot boots. This was
  chosen over documenting a power-cycle caveat and over enabling u-boot's
  generic bootcount framework.
- The running system learns its Slot from the kernel command line (u-boot
  passes `slot=A` or `slot=B`); scripts read `/proc/cmdline`.

### Wireless (ticket: Wireless bring-up prerequisite)

- Hardware is a Ralink RT5370 on USB (`148f:2573`) — *not* the SDIO Marvell
  88W8686 some Chumby documentation describes. The kernel driver
  (`rt2800usb`, RT53XX support) is already enabled and probes at boot;
  RT5370 carries its firmware in the device EEPROM, so **no external firmware
  files are needed**.
- Additions to the chumby defconfig: `wpa_supplicant` (with CLI and
  passphrase tools), avahi (daemon + utils), u-boot tools (for `fw_setenv`),
  watchdog userspace support, and the generic hostname set to `chumby` so the
  device advertises `chumby.local`.
- WiFi association is automatic on every boot: an init script runs
  wpa_supplicant against a stored configuration. This is required — after a
  reboot into a new Slot the device must come up reachable with no one
  touching it.
- DHCP client or static IP: static IP is acceptable and simpler for the bench
  network; the spec leaves the choice open but names mDNS `chumby.local` as
  the canonical addressing and static IP as the documented fallback.
- Known cosmetic issue: `regulatory.db` is missing (cfg80211 warning at boot);
  non-blocking on the bench, fix opportunistically if ever needed.

### Update script (ticket: Update protocol and invocation)

- One bash script, host-side (under `support/`), taking the built image paths
  with defaults pointing at the build output directory, running against
  `root@chumby.local`. No make target yet — noted as a future nicety.
- Preconditions, all enforced before any write: device reachable; Slot
  identity readable from `/proc/cmdline`; no lock file on the device
  (`/run/ab-update.lock`); target rootfs partition not mounted.
- Success signal: the remote side prints progress and an explicit `UPDATE OK`
  marker before rebooting; the desk script treats disconnect-after-marker as
  success, waits roughly a minute, then reconnects and verifies the kernel
  command line shows the new Slot. The reconnect check is what proves the new
  Slot boots.

### Spec depth

Per the developer's decision, this spec intentionally carries the concrete
implementation sketch (config symbols, bootcmd semantics, script behavior) so
the handoff is actionable. File-level paths are deliberately light here; the
implementation effort owns exact placement.

## Testing Decisions

Confirmed with the developer before writing this spec. Three seams, highest
first; no new seams beyond these, and no existing test infrastructure in this
Buildroot fork to reuse (board-level precedent is "the build succeeds and the
image boots").

1. **Update script CLI interface** (the one seam carrying real logic): the
   script is invoked against a target host/user with the device-side commands
   stubbed via PATH shims (fake ssh and remote helpers). Tests external
   behavior only: precondition refusals (unreachable, ambiguous Slot, lock
   file, mounted target), the ordering guarantee that verification precedes
   the env switch, and success-signal handling.
2. **Built-image partition contract**: a check script run against the built
   SD image after genimage — partition table layout (five regions at expected
   offsets/sizes/types) and each Slot's boot vfat containing the kernel image
   and dtb. Catches genimage regressions at build time without hardware.
3. **Manual on-hardware acceptance checklist** (per release, recorded in the
   runbook): WiFi auto-association after cold boot; `chumby.local` resolution
   from the desk; Slot confirmation clearing the unconfirmed marker; and the
   full fallback drill — deliberately corrupt the inactive Slot, reboot,
   observe One-shot fallback to the previous Slot; plus a watchdog-reset drill
   for the hang case. QEMU does not emulate i.MX23, so u-boot/Linux-side
   behavior cannot be automated further.

A good test here exercises only external behavior: script exit codes and
output, image layout facts, and observable device state — never the internals
of bootcmd or init scripts.

## Out of Scope

- Full RAUC / production-grade OTA: bundles, verification chains, signed
  updates, rollback policies. This is a dev-loop problem, not a fleet problem.
- U-Boot network boot in any role — as an update mechanism (the device has no
  wired Ethernet) and as a recovery route (ruled out by the developer; the
  existing serial kermit script is the last resort if both Slots are broken).
- Improving the serial/kermit path (baud rate, scripting). It stays as-is and
  is referenced only as the documented last-resort recovery.
- CI/automated update pipelines; a repo make-target wrapper for the update
  script (noted as a future nicety).
- Production hardening of the rootfs (read-only root, A/B integrity signing) —
  the mechanism works with a read-write rootfs and stays that way for now.

## Further Notes

- Device RAM is **64M** (confirmed from dmesg). wpa_supplicant + dropbear +
  avahi-daemon should fit, but memory headroom is a watch item during
  implementation; avahi is the documented first candidate to drop if it gets
  tight (fall back to static IP addressing).
- u-boot fork facts verified against the pinned commit
  (`dasdgw/u-boot`, `mx23_chumby` defconfig): env in MMC (persists), no
  bootcount framework, HUSH parser available, 3-second boot delay, FAT/EXT4/
  USB-storage commands present.
- The device already carries a Genesys USB hub with the WiFi dongle attached;
  the USB stack is exercised in normal operation.
- Context ADR: the kernel was bumped to 6.6 with mxs audio patches adopted
  (`.scratch`-adjacent ADR 0001) — the 6.6 kernel is what this mechanism runs
  on; nothing in this spec touches kernel audio work.
- Glossary terms used throughout: **Slot**, **One-shot fallback**,
  **Slot confirmation** (see `GLOSSARY.md`).
- Wayfinder provenance: decisions originate from tickets 01–05 under
  `.scratch/wifi-ab-update/issues/`; ticket 01 was closed as moot (u-boot
  netboot ruled out in both roles), tickets 03–05 are tasks whose findings are
  folded into the decisions above.
## Corrections (2026-12-06)

Post-implementation fact corrections (the decisions above stand; these
align the text with what was built and verified):

- **Wireless hardware**: the dongle is a Ralink RT2573 (`148f:2573`) on
  `rt73usb`, not an RT5370; firmware ships as `/lib/firmware/rt73.bin`
  (`BR2_PACKAGE_LINUX_FIRMWARE_RALINK_RT73=y`). Corrected in commit
  a788bb1aa3; the Wireless section predates that correction.
- **Success signal**: implemented as desk-side verification (reconnect +
  bootargs check) rather than a remote `UPDATE OK` marker — strictly
  stronger, and it removes any need for a device-side update script.
- **Static-IP fallback**: documented in `board/chumby/README.md`; the
  update script accepts a `CHUMBY_DEVICE=root@<ip>` override.
