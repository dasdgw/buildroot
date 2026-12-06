# 17: S41wifi udhcpc gives up before slow WiFi association completes

**What to build:** A freshly flashed slot must come up with a DHCP lease
without human intervention (the A/B update mechanism depends on it —
see the S41wifi header comment).

**Blocked by:** none

**Status:** resolved (hardware-verified 2026-12-06, cycle-2 rerun on freshly flashed card)

## Finding (2026-12-06)

After rebooting into Slot B, WiFi associated with the AP at t≈18 s but
**no DHCP lease** appeared and `ps` showed no `udhcpc` running. Manual
`udhcpc -i wlan0 -t 3 -T 3` obtained `192.168.0.227` instantly.

Root cause: association after USB enumeration of the rt73usb dongle
takes ~15–20 s, but `S41wifi` starts `udhcpc -b` with the default retry
window (3 attempts, short timeout). When the first discovers go out
before association completes, udhcpc exhausts its retries and exits —
the board boots but stays unreachable over the network.

The race is timing-dependent: on the next boot (Slot A) the same script
happened to start udhcpc after association and got a lease immediately.
That is exactly why this must be fixed rather than retried.

## Fix

`S41wifi` now runs `udhcpc -b -i $WIFI_IF -t 20 -T 3` — up to ~60 s of
retry attempts, covering association completing at any point in that
window.

## Verification

Pending: cycle 2 reboot into Slot B must show a lease within ~60 s of
boot without manual intervention.