# 04: hub pwr/nreset (and LCD reset) hogs are inert on 6.6

Status: resolved - landed in 94181f413d (hub nreset / LCD reset via gpio hogs)

**What to build:** The GPIO hogs that the Chumby device tree intends to hold
the USB hub power/enable lines and the LCD reset in a known state actually
take effect on 6.6.y — or, if the intended state turns out to be wrong for the
hardware, the lines are driven correctly and deliberately.

**Blocked by:** none

**Status:** resolved (hardware-verified 2026-12-06, live device)

## Background

`hog_pins_a` in `imx23-chumby.dts` (created by
`board/chumby/patches/linux/0002-add-chumby-falconwing-device-tree.patch`)
carries `gpio-hog; output-high;` alongside its `fsl,pinmux-ids`, and is
applied as the pinctrl controller's default state. On 5.16 that was enough for
the hog to drive the output.

On 6.6 it is not: `drivers/pinctrl/freescale/pinctrl-mxs.c` has no hog
handling at all, and `of_gpiochip_scan_gpios()`
(`drivers/gpio/gpiolib-of.c`) only honors `gpio-hog` for **child nodes of the
gpio controller** (`gpio@0`/`gpio@1` under `pinctrl@80018000`), requiring a
`gpios = <id flags>` property. The `hog_pins_a` node is neither a child of a
gpio controller nor has a `gpios` property — so on 6.6 the group is
**mux-only** and its `output-high` never takes effect.

Ticket 03 worked around this for the amp enable line by adding a proper hog
child under `&gpio0` (`amp_en_hog`, commit 7e08b3c75f). The same pattern
applies to the other lines muxed by `hog_pins_a`:

- `MX23_PAD_AUART1_CTS__GPIO_0_26` — USB hub PWRENA (schematic: active low)
- `MX23_PAD_AUART1_TX__GPIO_0_29` — hub nreset (schematic: active low, pulled
  high)
- `MX23_PAD_LCD_RESET__GPIO_1_18` — LCD reset (schematic: active low, pulled
  down)

Note the intended polarities differ per line (hub pwr/nreset are active-low
but the old hog said `output-high`), so each line's intended state needs to be
re-derived from the schematic before copying the pattern blindly.

## Acceptance criteria

- [x] Each of the three lines is either driven to its schematic-intended state
  by a real `&gpio0`/`&gpio1` hog child, or deliberately left as an input with
  its board pull-up/down (documented in the DTS comment)
- [x] The now-misleading `gpio-hog; output-high;` properties are removed from
  `hog_pins_a` (it is a mux group, not a hog group)
- [x] On hardware: hub enumerates and LCD comes up cleanly across reboots
  (no reliance on userspace GPIO poking)

## Comments

### 2026-12-05: triaged — ready-for-agent, polarities resolved from barebox

Triage evidence (barebox `arch/arm/boards/chumby_falconwing/falconwing.c`,
the same authoritative source used for ticket 03):

- `falconwing_init_usb()` drives **GPIO0.26 (hub PWRENA) HIGH** with the
  comment "USB power (active high)" — so the DTS header's "active low"
  annotation is wrong (or refers to the net name, not the level); barebox
  and the working 5.16 system both say **HIGH = hub powered**.
- The same function drives **GPIO0.29 (hub nreset) HIGH** to "bring USB hub
  out of reset" — **HIGH = released**.
- `chumby_fb_enable(1)` drives **LCD_RESET HIGH** to take the display out of
  reset — **HIGH = LCD enabled**.
- On 5.16 the (effective) `hog_pins_a` hog drove all three lines HIGH and the
  system worked, corroborating HIGH as the intended operating state for all
  three.

Mechanism: same as ticket 03's `amp_en_hog` — real hog children under
`&gpio0`/`&gpio1` with `output-high`; `hog_pins_a` stays a mux-only group
(its pad mux, drive strength and pull settings are unchanged — they were
already in effect on working 5.16 hardware and are out of scope to alter).
The misleading `gpio-hog; output-high;` properties are removed from
`hog_pins_a`.

### 2026-12-05: implemented, commit 94181f413d, hardware validation pending

Software side done on branch `chumby-audio`, commit `94181f413d`:

- `hub_nreset_hog` under `&gpio0` (`gpios = <29 GPIO_ACTIVE_HIGH>;
  output-high;`) and `lcd_reset_hog` under `&gpio1` (`gpios = <18
  GPIO_ACTIVE_HIGH>; output-high;`) in
  `board/chumby/patches/linux/0002-add-chumby-falconwing-device-tree.patch`.
- `hog_pins_a` is now mux-only: the inert `gpio-hog; output-high;`
  properties removed, pad mux and electrical settings untouched.
- Hub PWRENA (gpio0.26) deliberately not hogged — owned by the
  `reg_usb0_vbus` fixed regulator (drives it high when usb0 probes in
  host mode); a hog would fight the regulator's gpio request. Documented
  in the DTS comment block.
- Header datapoint comments corrected (PWRENA is driven high per barebox,
  not "active low" as previously annotated).

Verified: patch applies clean, `imx23-chumby.dtb` compiles and contains
both hog nodes (`fdtdump`: `hub-nreset-hog` gpios=<29>, `lcd-reset-hog`
gpios=<18>, both output-high), full `make linux-dirclean && make` builds
`output/images/sdcard.img`.

Remaining unchecked box is on-device only — flash `sdcard.img` and
confirm: USB hub enumerates (WiFi dongle visible), LCD comes up cleanly,
both survive reboots, no `gpiolib` hog errors in the kernel log.

### 2026-12-06: hardware-verified on live device

Last box closed with desk-side + visual evidence:

- USB hub enumerates (Genesys 05e3:0608) with the RT2573 dongle behind it
- Hogs active and driven HIGH in `/sys/kernel/debug/gpio`:
  `usb-hub-nreset` (gpio-29), `lcd-reset` (gpio-50 = GPIO1_18),
  `cpu-aud-ena` (gpio-8) — all `out hi`, no gpiolib hog errors in dmesg
- LCD comes up cleanly across reboots: panel renders prboom at native
  320×240 (mxsfb-drmdrmfb, backlight on, no display errors)