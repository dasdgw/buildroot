# Chumby One — build & hardware access runbook

Everything needed to build this repo and reach the physical device. Read this
before rebuilding or touching the hardware; the facts here were expensive to
rediscover (see git history for the session that paid for them twice).

## Building

Full clean build (the known-good incantation — takes a long while):

```sh
make clean && make chumby_defconfig && make -j"$(nproc)"
```

Incremental rebuilds (after editing configs, patches, or rootfs-overlay) just
need `make -j"$(nproc)"`. Use the wrapper to keep build spam out of your
context window — it tees the full log and shows only the tail:

```sh
./board/chumby/build.sh                    # make -j"$(nproc)"
./board/chumby/build.sh linux-rebuild       # any make target/args pass through
```

Artifacts land in `output/images/` (`sdcard.img`, `rootfs.ext2`, kernel, dtb).
Full build log: `output/logs/build.log`.

## Reaching the device

The device is a Chumby One (Falconwing, i.MX233) on your desk. Two access
paths, both needed at different times:

### Serial (always available, even before network comes up)

- USB serial adapter (FT232) on **`/dev/ttyUSB0` @ 115200 8N1**.
- After boot the kernel drops to a root console — press Enter for a root shell.
- Watch it live: `./board/chumby/serial-monitor.sh watch`
- Send one command and read the reply:
  `./board/chumby/serial-monitor.sh send 'dmesg | tail'`
- Port and baud can be overridden: `CHUMBY_SERIAL=/dev/ttyUSB1 ./board/chumby/serial-monitor.sh watch`

### SSH (once the device is up and on the network)

- `ssh chumby.local` — mDNS; the `~/.ssh/config` entry on the dev host
  carries the deploy key (`~/.ssh/chumby_deploy`) and the host-key flags.
  **Host keys change on every flash** (fresh rootfs), which is why
  `StrictHostKeyChecking=no` is baked into that entry — bare `ssh chumby.local`
  is the whole command.
- Fallback if mDNS doesn't resolve: static IP via the router's DHCP lease for
  MAC `94:0c:6d:8c:9b:df`, then `CHUMBY_DEVICE=root@<ip> ./update-chumby.sh`
  (see `README.md`).
- Password fallback (never used when the deploy key works): `root` / `root`.

## Power

Power-cycle is physical: the button on the back of the device. The agent
cannot do this — ask the human to press it, then watch serial to confirm the
boot. A u-boot env reset reboots identically to a power-on reset.

## Updating the running device

Wireless A/B update from the desk: `./board/chumby/update-chumby.sh`
(see `README.md`). Never `dd` over a running system except for the one-time
migration to the two-Slot layout (see `genimage.cfg` header).

## Desk-side checks

Run `./board/chumby/run-tests.sh` before committing anything in this
directory (see `README.md`).
