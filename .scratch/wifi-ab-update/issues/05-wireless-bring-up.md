# 05 — Wireless bring-up prerequisite

Type: task
Status: resolved

## Question

Get WiFi working from the running Linux on the bench device — the update
mechanism's whole premise depends on it, and today the image cannot associate
to any AP.

**Hardware correction (verified on device)**: WiFi is a **Ralink RT5370 on
USB** (`148f:2573`), *not* the Marvell 88W8686 on SDIO the mainline-Chumby
articles describe. `/sys/bus/sdio/devices/` is empty. The kernel driver
`rt2800usb.ko` (CONFIG_RT2800USB=m, RT53XX=y) is present in the image, and
RT53xx carries its firmware in the device EEPROM — **no external firmware
file is needed**. Work through:

1. **Detection**: `modprobe rt2800usb`, confirm the interface appears
   (`ifconfig -a` / `ip link`) and dmesg is clean.
2. **Firmware**: none needed for RT5370 — drop the libertas firmware thread
   entirely (it was charting-session error, corrected here).
3. **Userspace**: add `wpa_supplicant` (with `wpa_cli`/`wpa_passphrase`) and
   a DHCP client (busybox `udhcpc` applet, or static IP for the bench) to
   `chumby_defconfig`.
4. **Module loading**: either flip `RT2800USB`/`RT2X00*` to built-in (`=y`)
   or load `rt2800usb` at boot via init script.
5. **Verify end-to-end**: associate to the bench AP, get an address, and
   confirm SSH (dropbear, already in the image) is reachable from the dev
   machine — that's the "no touching the device" enabler.

Done when the device is SSH-reachable over WiFi from the desk with no
cable and no card swap.

## Comments

### 2026 session — kernel side verified working

- `wlan0` exists and the driver probed **automatically at boot** (dmesg at
  ~12s: `rt2x00_set_chip: Chipset detected - rt: 2573, rf: 0002, rev: 000a`,
  `minstrel_ht` selected). No manual modprobe needed — module auto-load
  already works, so checklist item 4 is done.
- `wlan0` MAC `94:0C:6D:8C:9B:DF`, up-but-unassociated. No external firmware
  needed, as expected for RT5370.
- Minor: `regulatory.db` missing (`cfg80211: failed to load regulatory.db`).
  Non-blocking on the bench; can be fixed with the wireless regulatory db
  package or an internal regdomain if it ever matters.
- Remaining work is userspace only: `wpa_supplicant`, a DHCP client (or
  static IP), and association on first boot.

### 2026 session — decisions recorded by the developer

- **WiFi association is automatic on every boot** — a small init script runs
  wpa_supplicant with a stored config. Required for the update mechanism:
  after a reboot into a new slot the device must come up associated without
  anyone touching it.
- **Addressing: `chumby.local` via mDNS.** `BR2_TARGET_GENERIC_HOSTNAME="chumby"`
  + `BR2_PACKAGE_AVAHI=y` + `BR2_PACKAGE_AVAHI_DAEMON=y` (+ utils for
  debugging). Static IP / DHCP reservation stays as the documented fallback
  if the desk can't resolve `.local`.
- Caveat for the spec: device has **64M RAM** (dmesg). wpa_supplicant +
  dropbear + avahi should fit, but memory headroom is worth watching; avahi
  is the first thing to drop if it gets tight.

## Answer

Resolved by the `wifi-ab-update-impl` effort. The acceptance drill
(`.scratch/wifi-ab-update-impl/issues/06-acceptance-drill.md`) records
WiFi + SSH from the desk as PASS: cold boot -> automatic WiFi association
(RT5370 via rt2800usb, udhcpc) -> `ssh root@chumby.local` from the dev
machine. All five checklist items above are covered by that work.
