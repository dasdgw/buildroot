# 11: rt73usb leaves 802.11 power save on by default

**What to build:** The Chumby One's WiFi must not sit in power-save mode,
because the A/B update mechanism depends on the device being reachable
over WiFi after every reboot.

**Blocked by:** none

**Status:** resolved (hardware-verified 2026-12-06, cycle-2 rerun on freshly flashed card)

## Finding (2026-12-05)

While diagnosing slow WiFi during update-cycle preparation, measured on
the live board (RT2573 dongle, `148f:2573`, bound to `rt73usb`):

- ping RTT host→board: min 7.8 / **avg 88 ms** / max 144 ms, 0 % loss
- after forcing power save off (one-shot `SIOCSIWPOWER` ioctl):
  min 2.7 / **avg 8.7 ms** / max 28 ms

Root cause: `WIPHY_FLAG_PS_ON_BY_DEFAULT` is set for every wiphy by
cfg80211, and every other rt2x00 driver clears it in its probe path
(`rt2800lib.c`, `rt2500usb.c`, `rt61pci.c`, `rt2500pci.c`) — but
`rt73usb.c` does not. The RT2573 therefore associates with power save
enabled: the AP buffers frames for the sleeping client, which adds
beacon-interval-scale latency and roughly halves bulk receive
throughput.

Note: `wpa_supplicant.conf` has no `ps` parameter (verified against
2.9 — the parser rejects it), and the board has no `iw`/`iwconfig`, so
the fix cannot live in the supplicant config or an init-script tool call.

## Resolution

Kernel patch `board/chumby/patches/linux/0018-rt73usb-disable-power-save-by-default.patch`
clears the flag in `rt73usb_probe_hw_mode()`, matching the sibling
drivers. Applied via `BR2_GLOBAL_PATCH_DIR`.

Effect proven live with an equivalent one-shot ioctl before the patch
existed; the patched-kernel behavior will be confirmed on the next
image flash (ticket 06, update-cycle item).

Decision (2026-12-06): keep as a Buildroot patch; do not upstream for
now. The one-line fix matches sibling-driver convention and is stable,
so it can be revisited for upstream submission later if desired.
Recipients, if ever sent: Stanislaw Gruszka, Helmut Schaa, Kalle Valo,
linux-wireless@vger.kernel.org (per get_maintainer.pl). Would need a
DCO sign-off and a rebase onto current mainline first.

Source: WiFi diagnosis session, live-board measurements.