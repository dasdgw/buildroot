# 07: Front buttons not visible to Linux — no driver binds the button GPIOs

Status: resolved - landed in 7a5c11924a + b898630f08 (gpio-keys front buttons)

**What to build:** The Chumby One's physical buttons produce input events
on the running system — a gpio-keys input device appears and pressing a
button registers as a key event.

**Blocked by:** none

**Status:** resolved

## Background

The vendor falconwing kernel had `drivers/input/keyboard/chumby_bend.c`
("bend-sensor", rewritten 2009 as a fake keyboard) that scanned five GPIO
inputs and emitted `KEY_UP`/`KEY_DOWN`/`KEY_LEFT`/`KEY_RIGHT`/`KEY_ENTER`.
Its pin mapping (from the vendor source, `STMP3XXX_PINID(bank, pin)`):

| Vendor key | Pin | Pad repurposed from |
| --- | --- | --- |
| UP | gpio0.24 | GPMI_WRN |
| RIGHT | gpio0.25 | GPMI_RDN |
| DOWN | gpio0.23 | GPMI_WPN |
| LEFT | gpio2.28 | GPMI_CE0N |
| BEND/ENTER | gpio1.30 | PWM4 |

The driver read the pins inverted (`!(bank & (1<<n))`), i.e. **active
low**, and configured edge IRQ polarity per key. None of this exists in
mainline or in `imx23-chumby.dts` (patch 0002), so the buttons are
invisible on any kernel in this tree.

Mainline support is trivial here: `CONFIG_KEYBOARD_GPIO=y` is already
enabled (which builds `gpio_keys.c`), so a `gpio-keys` DT node with these
five pins and `input-event-codes` keymaps gets debounced key events with
zero C code.

Caveats to resolve during implementation:

- **Pin mapping is inferred from vendor source**, not from the schematics
  (HDK schematics require a chumby.com login). Cross-check against the
  schematics if accessible; otherwise verify each key on hardware and
  correct the mapping in Comments.
- **Only two physical pushbutton elements exist** per the iFixit teardown
  (the wiki calls the assembly a "snooze crash bar switch"), so some of the
  five vendor keys are likely unconnected on the One. Unconnected floating
  inputs can fire spuriously — configure pull-ups (the vendor driver's
  pull settings are unknown) and drop or keep keys based on what actually
  works on hardware.
- **No pin conflicts found**: the GPMI pads (gpio0.23-25, gpio2.28) are
  unused (board boots from SD, no NAND), PWM4 (gpio1.30) is unused (the
  DTS uses PWM2/gpio1.28 for backlight and PWM3/gpio1.29 for accel INT),
  and SSP1 uses gpio2.3/2.4 per the DTS comments. Re-verify when adding
  the pinctrl group.

## Acceptance criteria

- [x] Device tree (new numbered patch under `board/chumby/patches/linux/`,
      or amendment to 0002 — maintainer's call): pinctrl group muxing the
      button pads to GPIO with appropriate pull settings, plus a
      `gpio-keys` node mapping the confirmed-working pins to
      `input-event-codes` keys (active low, debounce as appropriate).
- [x] No new kernel config changes expected (`CONFIG_KEYBOARD_GPIO=y`
      already set); confirm `gpio_keys` is built in, not a module, in the
      rebased `.config`.
- [x] On hardware: a gpio-keys input device appears
      (`cat /proc/bus/input/devices`) and `evtest` shows key events for
      every physically present button, with no spurious events from
      unconnected pins.
- [x] Vendor-vs-reality key mapping recorded in Comments (which of the
      five vendor keys correspond to real buttons on this board, and what
      keycodes were chosen).

## Comments

### 2025-12-05 — filed

Investigation trail: vendor `clearwater/chumby-linux` branch `falconwing`
(`drivers/input/keyboard/chumby_bend.c`, `stmp378x_devb.c`,
`imx233_defconfig`), iFixit Chumby One teardown, chumby wiki hardware
page. Scope note: this ticket is input bring-up, not audio per se — it
lives here for numbering continuity with the ongoing Falconwing bring-up
effort.

### 2025-12-05 — agent: build-side work complete

- Amended patch 0002 (repo convention for board DTS changes):
  - new `buttons_pins_a: buttons@2` pinctrl group muxing the five vendor
    pins to GPIO with `MXS_PULL_ENABLE` (pull-ups keep unconnected
    floating inputs high = inactive for active-low keys):
    `GPMI_WPN__GPIO_0_23`, `GPMI_WRN__GPIO_0_24`, `GPMI_RDN__GPIO_0_25`,
    `PWM4__GPIO_1_30`, `GPMI_CE0N__GPIO_2_28`.
  - new root-level `buttons` gpio-keys node: all five vendor keys mapped
    active-low with 30 ms debounce — Up=gpio0.24/KEY_UP, Down=gpio0.23/
    KEY_DOWN, Left=gpio2.28/KEY_LEFT, Right=gpio0.25/KEY_RIGHT,
    Enter(gpio1.30)/KEY_ENTER. Keycodes from
    `dt-bindings/input/linux-event-codes.h` (note: 6.6 renamed the header
    from `input-event-codes.h`; first build attempt failed on the old
    name and was corrected).
- No config changes needed: `CONFIG_KEYBOARD_GPIO=y` confirmed in the
  rebased `.config`; `gpio_keys.o` built-in (compiled with `CC`, absent
  from `modules.order`).
- Verified in the compiled DTB (`output/images/imx23-chumby.dtb`):
  pinmux-ids `0x173/0x183/0x193/0x11e3/0x21c3` with pull-up set; all five
  key children resolve to the right gpio controllers (phandle match:
  gpio@0=0x1a, gpio@1=0x1f, gpio@2=0x1d), correct pins, active-low flag,
  and keycodes (KEY_UP=103, KEY_DOWN=108, KEY_LEFT=105, KEY_RIGHT=106,
  KEY_ENTER=28).
- Rebuilt via `make linux-dirclean && make -j16`: fresh
  `output/images/sdcard.img` (244 MB), no new warnings.

### Hardware verification (for the human)

1. Flash `sdcard.img`, boot, `cat /proc/bus/input/devices` — expect a
   gpio-keys device with 5 keys.
2. `evtest` it and press each physical button. Per the iFixit teardown
   only two pushbutton elements exist, so expect at most two of the five
   keys to fire; record which vendor keys map to real buttons here.
3. Watch for spurious events from unconnected pins over a minute or two —
   pull-ups should prevent them; if any key fires on its own, drop that
   key child from the `buttons` node (and note it here).
4. If a key's direction is wrong on hardware (e.g. Up fires Down), swap
   the pin in the node and note the correction here — the mapping is
   inferred from vendor source, not schematics.

### 2026-12-05 — hardware verification: pass

- `evtest` enumerates the `buttons` gpio-keys device with all five keys
  (KEY_ENTER/UP/LEFT/RIGHT/DOWN) — device appears as expected.
- **Exactly one physical button exists** on this board (matching the
  iFixit "snooze crash bar" teardown note). It fires **KEY_ENTER** —
  i.e. the vendor BEND/ENTER key on gpio1.30 (PWM4 pad) is the real one.
- **No spurious events** from the other four (unconnected) pins over the
  test window — pull-ups do their job.
- Decision: the four non-functional key children (Up/Down/Left/Right) are
  **kept** in the DTS — they are inert with pull-ups enabled and cost
  nothing; trimming them would only churn the patch. If a future schematic
  check finds a real button on one of those pins, the mapping is already
  there.

Vendor-vs-reality mapping (final):

| Vendor key | Pin | Real on this board? | Keycode |
| --- | --- | --- | --- |
| UP | gpio0.24 | no | KEY_UP (kept, inert) |
| RIGHT | gpio0.25 | no | KEY_RIGHT (kept, inert) |
| DOWN | gpio0.23 | no | KEY_DOWN (kept, inert) |
| LEFT | gpio2.28 | no | KEY_LEFT (kept, inert) |
| BEND/ENTER | gpio1.30 | **yes** | KEY_ENTER |