# 02: mxs-builtin-audio card appears on the device

Status: resolved - landed in f1b1b89eeb (mxs-builtin-audio card enabled)

**What to build:** The adopted mxs-builtin-audio driver series (plus its hard
dependencies only) runs on the device, the Chumby device tree is reconciled
with the driver's expected bindings, and the ALSA card registers: the device
lists an `mxs-builtin-audio` card and the driver probes without errors.
Output may not be audible yet — card registration is the slice boundary.
Adopted patches carry attribution to their author.

**Blocked by:** 01 (Kernel boots clean on 6.6.y)

**Status:** resolved (hardware-verified 2026-12-06, live device)

- [x] Audio patch series vendored under the board patch directory with this repo's numbering, attribution in patch headers
- [x] Only audio-relevant patches and their hard dependencies adopted (TV-out, PXP, NAND fixes excluded)
- [x] Kernel config enables the driver and its dependencies
- [x] Chumby device tree's built-in codec / CPU-DAI / card nodes match the adopted driver's bindings
- [x] On hardware: driver probes cleanly (no error lines in the kernel log for the audio devices)
- [x] On hardware: the ALSA device list shows the `mxs-builtin-audio` card
## Comments

### 2025-12-04: agent work complete, hardware validation pending

Software side done on branch `chumby-audio`, commit `f1b1b89eeb`: audio patch
series vendored under `board/chumby/patches/linux/` (0003–0017, attribution in
patch headers), kernel config enables mxs-builtin-audio and dependencies, Chumby
device tree reconciled with the driver's bindings. Kernel builds, DTB compiles,
`sdcard.img` builds.

Remaining unchecked boxes are on-device checks only — flash
`output/images/sdcard.img` and confirm the driver probes without errors and
`aplay -l` lists the `mxs-builtin-audio` card.

### 2026-12-06: hardware-verified on live device

`/proc/asound/cards` lists `mxs-builtin-audio` (simple-card); no audio
probe errors in the kernel log (only the known LRADC touchscreen WARNING
and missing regulatory.db, neither audio-related). The "hardware
validation pending" note above is superseded — audibility confirmed via
ticket 03.
