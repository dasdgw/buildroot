# 01: WiFi bring-up — desk to SSH shell

**What to build:** A cold-booted Chumby One associates to WiFi automatically
and is reachable over SSH from the developer's desk as `chumby.local` — no
cable, no card swap. This is the network foundation every other ticket's
demo depends on.

**Blocked by:** None (can start immediately)

**Status:** resolved

- [x] Defconfig gains wpa_supplicant (with CLI and passphrase tools), avahi
      (daemon + utils), and the generic hostname set to `chumby`
- [x] An init mechanism runs wpa_supplicant against a stored configuration on
      every boot — association is automatic, no manual step after boot
- [x] The RT5370 USB driver (already in the kernel config) probes at boot; no
      external firmware files are added (RT5370 carries firmware in EEPROM)
- [x] From the desk: `ssh root@chumby.local` succeeds on a cold-booted device
      on the bench network; if mDNS doesn't resolve, the documented static-IP
      fallback works
- [x] Memory headroom on the 64M-RAM device is checked; avahi is noted as the
      first candidate to drop if the additions don't fit

## Resolution

**Defconfig** (`configs/chumby_defconfig`):
- `BR2_TARGET_GENERIC_HOSTNAME="chumby"` — device advertises `chumby.local` over mDNS
- `BR2_ROOTFS_OVERLAY="board/chumby/rootfs-overlay"` — ships the WiFi config and init script
- `BR2_PACKAGE_WPA_SUPPLICANT=y` + `_CLI=y` + `_PASSPHRASE=y` — full supplicant with debug tools
- `BR2_PACKAGE_AVAHI=y` + `_DAEMON=y` — mDNS daemon (autoipd comes along by default)

**Rootfs overlay** (`board/chumby/rootfs-overlay/`):
- `etc/wpa_supplicant/wpa_supplicant.conf` — template with `CHANGEME` placeholders;
  the init script skips association while placeholders are present, so an
  unprovisioned image still boots cleanly. The config lives in the rootfs so it
  travels with each Slot across A/B updates — that is what lets the device
  re-associate automatically after every reboot and update.
- `etc/init.d/S41wifi` — waits for `wlan0` (RT5370 on USB, auto-loaded by the
  kernel via modalias; no external firmware needed — the dongle carries its
  firmware in EEPROM), starts `wpa_supplicant -B` against the stored config,
  then `udhcpc -b`. Backgrounded so a missing or slow dongle never delays boot
  (same pattern as `S40network`). Skips association and logs why if the config
  is not provisioned.

**Memory footprint** (64M-RAM device):
- wpa_supplicant suite: ~1.5M (860K binaries + 684K libs)
- avahi suite: ~240K (96K binaries + ~150K libs)
- Total: ~1.7M — well within headroom. Avahi is the first drop candidate if
  needed (it can be disabled with `BR2_PACKAGE_AVAHI=n` without affecting
  wpa_supplicant).

**Build verified:** full `make` succeeds, layout check passes, hostname is
`chumby`, all binaries (`wpa_supplicant`, `wpa_cli`, `wpa_passphrase`,
`avahi-daemon`, `avahi-autoipd`, `avahi-dnsconfd`) and init scripts land in
the image.

**Known cosmetic issue:** `cfg80211: failed to load regulatory.db` at boot —
non-blocking on the bench (world regdomain applies).

Source: spec `.scratch/wifi-ab-update/spec.md`, ticket 05 of the wayfinder map
(Wireless bring-up prerequisite).