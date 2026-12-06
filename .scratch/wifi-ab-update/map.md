# Map: wifi-ab-update

Labels: wayfinder:map

## Destination

A decision + spec for a card-swap-free update mechanism for the Chumby One
(Falconwing): a minimal A/B update over WiFi from the *running* Linux system.
Acceptance bar: **no touching the device** — a new image lands on the device
from the developer's desk with no SD swap, no serial cable, no button press.
This map produces decisions and a spec only; implementation is a separate effort.

## Notes

- Domain: embedded Linux dev loop on i.MX233 (Chumby One). See `GLOSSARY.md`.
- Skills to consult per session: grilling, domain-modeling (HITL tickets),
  research (AFK tickets).
- Settled in charting session:
  - Transport: WiFi-based update from running Linux (leading candidate).
    U-Boot TFTP is expected to be dead (no wired Ethernet on the device;
    WiFi is a Ralink RT5370 on USB — no WiFi stack in u-boot) — ticket 01
    confirms.
  - Mechanism: **minimal A/B**, not full RAUC. No bundles, no production OTA.
  - Image transfer: `scp` the whole built `rootfs.ext4` image, `dd` into the
    inactive slot. Bit-exact, simple.
  - Slot selection: u-boot env var with one-shot "try B, fall back to A"
    marker so a bad update self-heals on next reboot.
  - A slot = boot-vfat (zImage+dtb) + rootfs-ext4 pair; kernel updates ride
    along with rootfs updates.
  - Invocation: manual script first; a repo make/script target is an
    implementation nicety noted in the spec, not a decision here.
  - Addressing: **decided** — mDNS `chumby.local` via avahi (hostname
    `chumby`), static IP / DHCP reservation as documented fallback; the
    spec names mDNS as the canonical way.
  - WiFi association: **automatic on every boot** (init script + stored
    wpa_supplicant config) — required so a reboot into a new slot comes up
    reachable with no one touching the device.
  - Device RAM is **64M** (dmesg) — tighter than assumed; watch headroom,
    avahi is the first candidate to drop if it gets tight.
  - **Recovery route: kermit serial only.** The developer ruled out a u-boot
    fallback route (no USB Ethernet TFTP rig): the existing serial kermit
    script is the last resort, and effort goes into stabilizing the WiFi A/B
    path instead. No u-boot recovery work on this map.
  - Storage: 16GB SD cards — ample headroom for two slots (confirmed: p1 16M
    u-boot, p2 16M boot vfat, p3 200M rootfs, ~15.7GB card).
  - Verified (ticket 03): rootfs mounts read-write; access today is serial;
    dropbear is in the image but there is no network yet.
  - Gap found: the image cannot do WiFi at all today. Hardware correction:
    WiFi is a **Ralink RT5370 on USB** (148f:2573), not the 88W8686/SDIO the
    mainline-Chumby articles describe. Driver `rt2800usb.ko` is present and
    RT5370 needs no external firmware; what's missing is `wpa_supplicant`,
    a DHCP client, and module auto-load. Tracked as ticket 05.
- Existing assets: `board/chumby/uartboot-imx233.script` (serial loadb path,
  kept as recovery-of-last-resort, out of scope to improve),
  `board/freescale/common/mxs/genimage.cfg.template` (current single-slot
  layout), u-boot fork `dasdgw/u-boot` @ `mx23_chumby` defconfig.

## Decisions so far

<!-- one line per closed ticket: gist + link to the ticket -->

- [Target fact check](issues/03-target-fact-check.md): rootfs is rw, layout is
  16M/16M/200M on a 16GB card, access is serial-only today; WiFi bring-up is
  an unmet prerequisite, spun off as ticket 05.
- [U-Boot network boot feasibility](issues/01-uboot-network-boot-feasibility.md):
  closed as moot — u-boot netboot ruled out in both roles; the env-persistence
  and bootcount facts folded into ticket 02 as design inputs.
- [A/B slot layout and fallback](issues/02-ab-slot-layout-and-fallback.md):
  geometry settled (u-boot | A.boot 16M | A.rootfs 512M | B.boot 16M |
  B.rootfs 512M, rest unpartitioned); streaming dd over ssh with sha256
  verify; one-shot fallback via persistent u-boot env (`boot_slot` +
  `boot_unconfirmed`, cleared by Linux via fw_setenv); slot passed to Linux
  in bootargs; one-time dd migration documented.
- [Update protocol and invocation spec](issues/04-update-protocol-and-invocation.md):
  streaming transfer + sha256 verify before env switch; `UPDATE OK` +
  reconnect check as the success signal; lockfile and mount checks as
  preconditions; hang hole closed with hardware watchdog + bootcmd attempt
  counter; single `support/update-chumby.sh`; spec to include the concrete
  implementation sketch.
- [Spec](spec.md): published, `Status: ready-for-agent` — all decisions above
  synthesized into the handoff spec with the agreed test seams. The map's
  destination is reached; implementation is a separate effort.
  **Update (2026-12-06):** the separate effort completed — see
  `.scratch/wifi-ab-update-impl/`; spec and all tickets now resolved.

## Not yet specified

## Not yet specified

(fog empty — every decision ticket is resolved; the remaining work is
writing the spec itself, which is the destination's deliverable.)

## Out of scope

- Full RAUC / production-grade OTA: bundles, verification, signed updates,
  rollback policies. Ruled out in charting — this is a dev-loop problem.
- Improving the serial/kermit path (faster baud, better scripting). It stays
  as-is; at most the spec references it as the last-resort recovery route.
- CI/automated update pipelines. The make-target nicety from Q9 is noted in
  the spec as future work, not decided here.
- U-Boot network boot as the **update** mechanism. Ticket 01 confirms the
  WiFi path dead for that; if a wired route somehow revives, that's a
  destination-redrawing conversation, not a route on this map.
- A u-boot **recovery** route (USB Ethernet TFTP rig). Ruled out by the
  developer: the existing serial kermit script is the last resort, and effort
  goes into stabilizing the WiFi A/B path instead.
- Verifying u-boot network-boot feasibility as a research question
  ([U-Boot network boot feasibility](issues/01-uboot-network-boot-feasibility.md),
  closed as moot): with netboot out of scope in both roles, confirming it
  dead serves nothing; the facts that still mattered live in ticket 02.