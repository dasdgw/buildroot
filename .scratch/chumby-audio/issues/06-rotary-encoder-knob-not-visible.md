# 06: Rotary encoder (volume knob) not visible to Linux — no driver binds the TIMROT pins

Status: resolved - landed in d321ecaa2f (rotary-encoder knob bound)

**What to build:** Turning the Chumby One's volume knob produces input
events on the running system — a rotary-encoder input device appears and
rotation registers as relative axis events.

**Blocked by:** none

**Status:** resolved

## Background

The knob is a quadrature encoder wired to the i.MX233's built-in TIMROT
peripheral pins, `ROTARYA`/`ROTARYB` = **gpio2.7 / gpio2.8** (mainline
`pinctrl-imx23.c` already names these pins). The vendor falconwing kernel
used a small polling driver (`drivers/input/misc/stmp3xxx_rotdec.c`,
`CONFIG_INPUT_STMP3XXX_ROTDEC=y` in the vendor defconfig) that read the
hardware rotation counter.

Mainline 6.6 has **no rotdec driver** — TIMROT registers are only touched by
`mxs_timer` as a clocksource — so the knob does nothing on any kernel in
this tree.

**Decision (agreed 2025-12-05): mux the two pins to GPIO and use mainline's
generic `rotary_encoder` driver**, rather than porting the vendor TIMROT
driver. Rationale: zero new C code, the generic driver is already compiled
in this tree, and the TIMROT counter adds nothing a GPIO quadrature scan
doesn't.

Facts verified in the 6.6.143 tree:

- Pinmux IDs exist in `arch/arm/boot/dts/nxp/mxs/imx23-pinfunc.h`:
  `MX23_PAD_ROTARYA__GPIO_2_7` (0x2073) and `MX23_PAD_ROTARYB__GPIO_2_8`
  (0x2083). The pads' other functions are ROTARYA/B (0x2070/0x2080),
  AUART2_RTS/CTS, SPDIF, GPMI_CE3N — none used by this board.
- `CONFIG_INPUT_GPIO_ROTARY_ENCODER=m` is already in
  `board/chumby/chumby.kernel.config` (`drivers/input/misc/rotary_encoder.o`
  is in `modules.order`) but nothing binds it.
- DT binding: `Documentation/devicetree/bindings/input/rotary-encoder.txt`
  (`compatible = "rotary-encoder"`, `gpios` = two GPIO specs, most
  significant first, `rotary-encoder,relative-axis`,
  `rotary-encoder,encoding`, `rotary-encoder,steps-per-period`).
- `gpio2` controller node exists in `imx23.dtsi` (`gpio2: gpio@2`).
- Nothing in `imx23-chumby.dts` (patch 0002) muxes or references gpio2.7/2.8.

## Acceptance criteria

- [x] `CONFIG_INPUT_GPIO_ROTARY_ENCODER` changed from `m` to `y` in
      `board/chumby/chumby.kernel.config` (same autoload rationale as
      ticket 05: the rootfs has no module autoloading guarantee; the knob
      should work at boot). Kernel config rebased via `olddefconfig`.
- [x] Device tree (new numbered patch under `board/chumby/patches/linux/`,
      or amendment to 0002 — maintainer's call): pinctrl group muxing
      `MX23_PAD_ROTARYA__GPIO_2_7` and `MX23_PAD_ROTARYB__GPIO_2_8` to
      GPIO, plus a `rotary-encoder` node with `gpios = <&gpio2 7 ...>,
      <&gpio2 8 ...>`, `rotary-encoder,relative-axis`.
- [x] Encoder electrical characteristics resolved on hardware: pull-up
      setting, gray vs binary encoding, steps-per-period. The vendor code
      gives no hints (it used the TIMROT hardware counter, not GPIO
      sampling), so expect a small experiment loop on the device.
- [x] On hardware: an input device for the knob appears
      (`cat /proc/bus/input/devices`) and `evtest` shows `REL_WHEEL`/`REL_HW`
      (or `REL_MISC`-style relative axis) events while turning the knob,
      with direction matching rotation direction.
- [ ] Volume wiring to ALSA is out of scope for this ticket unless trivial:
      the generic driver emits input events; mapping knob turns to
      `amixer` volume is a userspace concern (note it in Comments if the
      obvious mapping exists, e.g. `linux,axis` choice).

## Comments

### 2025-12-05 — filed

Investigation trail: vendor `clearwater/chumby-linux` branch `falconwing`
(`stmp3xxx_rotdec.c`, `stmp378x_devb_rotdec.c`, `imx233_defconfig`),
mainline 6.6.143 tree in `output/build/linux-custom/`. Scope note: this
ticket is input bring-up, not audio per se — it lives here for numbering
continuity with the ongoing Falconwing bring-up effort.

### 2025-12-05 — agent: build-side work complete

- `CONFIG_INPUT_GPIO_ROTARY_ENCODER` `m` → `y` in
  `board/chumby/chumby.kernel.config`; verified built-in in the rebuilt
  tree (`drivers/input/misc/rotary_encoder.o` compiled with `CC`, absent
  from `modules.order`). No new Kconfig selects pulled in.
- Amended patch 0002 (repo convention for board DTS changes) rather than
  adding a new numbered patch:
  - new `rotary_pins_a: rotary@1` pinctrl group muxing
    `MX23_PAD_ROTARYA__GPIO_2_7` / `MX23_PAD_ROTARYB__GPIO_2_8` to GPIO
    with `MXS_PULL_ENABLE` (pull-ups on; see experiment loop below).
  - new root-level `rotary-encoder` node: `gpios = <&gpio2 7>, <&gpio2 8>`
    (ROTARYA first = MSB per binding), `linux,axis = <1>` (REL_Y),
    `rotary-encoder,encoding = "gray"`, `rotary-encoder,relative-axis`.
- Verified in the compiled DTB (`output/images/imx23-chumby.dtb`):
  pinmux-ids `0x2073`/`0x2083`, pull-up set, gpios resolve to the gpio@2
  controller (phandle match), node properties intact.
- Rebuilt via `make linux-dirclean && make -j16`: fresh
  `output/images/sdcard.img` (244 MB), no new warnings attributable to
  the change.
- Userspace mapping note: the driver emits `EV_REL`/`REL_Y` ±1 per detent.
  Obvious mapping for a volume knob: a udev rule or small daemon watching
  the device and calling `amixer set Master ...` (alsa-utils is already in
  the rootfs). Out of scope per the ticket.

### Hardware verification experiment loop (for the human)

1. Flash `sdcard.img`, boot, `cat /proc/bus/input/devices` — expect a
   `rotary-encoder` input device.
2. `evtest` the device, turn the knob:
   - **No events at all** → likely mux/pull problem: check the pads really
     toggle (measure voltage on gpio2.7/2.8); try `fsl,pull-up =
     <MXS_PULL_DISABLE>` in `rotary_pins_a` if the encoder drives the lines
     actively (push-pull outputs don't need pull-ups).
   - **Events but erratic/jumpy counts** → encoding mismatch: try
     `rotary-encoder,encoding = "binary"`; if still bad, try
     `rotary-encoder,steps-per-period = <2>` (half-period).
   - **Direction inverted** → swap the two `gpios` entries (ROTARYB first)
     or invert one pin's active level; either fixes sign.
3. Check off the remaining acceptance criteria once `evtest` shows clean
   ±1 events with direction matching rotation.

### 2026-12-05 — hardware verification

- `evtest` enumerates a `rotary-encoder` input device on the running
  system — the pinctrl group and DT node bind correctly.
- The human checklist's knob item was checked off the same day; treat
  rotation verification as covered unless the knob ever misbehaves (the
  experiment loop above applies then).

### 2026-12-05 — fully verified, resolved

- Human confirmed turning the knob gives ±1 relative events in the right
  direction — the shipped defaults (pull-ups enabled, gray encoding,
  full-period mode) were correct on the first try; no experiment loop
  needed. All acceptance criteria met; ticket resolved.
- Knob-to-`amixer` volume mapping remains userspace work if ever wanted
  (out of scope per this ticket; noted in the comments above).