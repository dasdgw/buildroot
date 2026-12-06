# 01 — U-Boot network boot feasibility on i.MX23 / Chumby One

Type: research
Status: resolved

## Question

Confirm or kill the U-Boot TFTP/netboot path definitively, and inventory what
the u-boot fork actually gives us for the A/B design:

1. Does the Chumby One have any wired Ethernet path (RJ45, debug header PHY,
   USB host Ethernet supported by u-boot)? Expected answer: no — networking is
   Marvell 88W8686 on SDIO (libertas), Linux-only.
2. Does `dasdgw/u-boot` (mx23_chumby defconfig, current pin) have any working
   network driver (i.MX23 FEC, USB-eth, libertas)? If yes, TFTP boot is alive;
   if no, it's dead and the WiFi-from-Linux route is the only transport.
3. Does u-boot env persist across power cycles on this board (env in NVRAM vs
   RAM)? This decides where the one-shot fallback marker can live.
4. Does this u-boot support a bootcount / fallback mechanism natively, or does
   the fallback marker have to be a plain env var the update script sets?

Findings recorded here; the map's ticket 02 design waits on the answers.

## Answer

Closed as moot without investigation. The developer ruled out u-boot network
boot in both roles — as an update mechanism (out of scope from charting) and
as a recovery route (kermit serial is the last resort) — so questions 1–2
(confirming TFTP dead) no longer serve anything. The two facts that still
mattered — u-boot env persistence across power cycles and native
bootcount/fallback support — were folded into ticket 02 as design inputs for
the slot-layout grilling, where they can be checked directly against the
`dasdgw/u-boot` fork's config.