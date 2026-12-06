# board/chumby — Chumby One (Falconwing) support

Building and reaching the physical device: see `HARDWARE.md`.

## Addressing the device

The canonical address is `chumby.local` (avahi/mDNS; hostname set by
`chumby_defconfig`). `update-chumby.sh` targets it by default.

If mDNS doesn't resolve from your desk — the documented static-IP fallback:

1. Find the device's current IP. It is DHCP-assigned (`udhcpc` at boot),
   so check your router's lease table for MAC `94:0c:6d:8c:9b:df`, or
   scan the local network: `arp -a | grep -i 94:0c:6d`.
2. Point the script (or any ssh) at that address:

   ```sh
   CHUMBY_DEVICE=root@192.168.0.42 ./update-chumby.sh
   ```

The mechanism never depends on mDNS alone; `.local` is just the zero-config
default.

## One-time migration to the two-Slot layout

Cards built before the A/B layout must be re-flashed once with `dd` (the
partition table changes). See the header comment of `genimage.cfg`. Every
update after that lands wirelessly via `update-chumby.sh`.

## Tests

Run `./run-tests.sh` before committing anything in this directory — it runs
the quoting lint, the shell-quoting characterization tests, the update-script
tests, and (where gcc exists) the u-boot harness.