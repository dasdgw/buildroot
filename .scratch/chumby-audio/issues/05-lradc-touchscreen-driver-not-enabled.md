# 05: LRADC touchscreen driver not enabled — no touch input on any kernel

Status: resolved - landed in 66bae27b5c (mxs-lradc touchscreen enabled); boot-time ticket 02 fixed its WARN, hardware-verified 2026-12-06

**What to build:** The Chumby One's resistive touchscreen produces input
events on the running system — an input device appears and taps register as
touch events.

**Blocked by:** none

**Status:** resolved

## Background

The touchscreen on the Falconwing hangs off the LRADC:
`imx23-chumby.dts` (created by
`board/chumby/patches/linux/0002-add-chumby-falconwing-device-tree.patch`)
has

```
lradc@80050000 {
    status = "okay";
    fsl,lradc-touchscreen-wires = <4>;
};
```

The mainline driver that binds to that node is `mxs-lradc-ts`
(`drivers/input/touchscreen/mxs-lradc-ts.c`), which depends on
`CONFIG_MFD_MXS_LRADC`.

Neither symbol is enabled in `board/chumby/chumby.kernel.config`:

- `CONFIG_MFD_MXS_LRADC` — not set (verified in the built
  `output/build/linux-custom/.config`: `# CONFIG_MFD_MXS_LRADC is not set`)
- `CONFIG_TOUCHSCREEN_MXS_LRADC` — absent entirely

The only touch-related symbols enabled are `CONFIG_TOUCHSCREEN_ADS7846=m`
and `CONFIG_TOUCHSCREEN_MC13783=m`, and neither binds to anything in the
Chumby DTS (no ADS7846/MC13783 touch nodes exist).

This is **not a 6.6 regression**: the pre-bump 5.16.3 config
(`git show 093d9b166e~1:board/chumby/chumby.kernel.config`) has the same gap
— only `ADS7846=m` and `QT1070=y`. Touch input has likely never worked in
this fork, so the human checklist's "touchscreen works" item (and spec user
story 7) has been failing for reasons unrelated to the kernel bump.

## Acceptance criteria

- [x] `CONFIG_MFD_MXS_LRADC` and `CONFIG_TOUCHSCREEN_MXS_LRADC` enabled in
      `board/chumby/chumby.kernel.config` (module or built-in — the agent's
      call, but note the rootfs has no module autoloading guarantee beyond
      the kernel's own modprobe callout; built-in `y` is the safe choice for
      a device that must work at boot)
- [x] Kernel config rebased via `olddefconfig`, build produces a bootable
      `sdcard.img` with no new warnings attributable to the change
- [x] On hardware: an input device for the touchscreen appears
      (`cat /proc/bus/input/devices`), and `evtest` shows coordinate events
      on tap
- [x] Human-checklist touchscreen item re-run and checked off (or a new
      issue filed if taps register but are mis-calibrated — LRADC touch
      typically needs a userspace calibration/transform, which would be a
      separate concern)

## Comments

### 2025-12-05 — agent: build-side work complete

- Added `CONFIG_TOUCHSCREEN_MXS_LRADC=y` next to the other touchscreen
  symbols and `CONFIG_MFD_MXS_LRADC=y` in the MFD section of
  `board/chumby/chumby.kernel.config`. Both built-in (`y`) per the ticket's
  guidance — the device must work at boot with no module autoloading.
- `olddefconfig` rebase pulled in the selects automatically:
  `CONFIG_MFD_CORE=y` and `CONFIG_STMP_DEVICE=y` (both previously unset).
- Verified binding chain end-to-end in the 6.6.143 tree: DTS node
  `fsl,imx23-lradc` (from patch 0002, `status = "okay"`,
  `fsl,lradc-touchscreen-wires = <4>`) binds `drivers/mfd/mxs-lradc.c`,
  which reads the wires property (4-wire supported) and instantiates the
  `mxs-lradc-ts` MFD cell that `drivers/input/touchscreen/mxs-lradc-ts.c`
  probes. No DTS changes needed.
- Rebuilt: `mxs-lradc.o` and `mxs-lradc-ts.o` compile clean (no warnings),
  symbols present in `System.map` as built-in, and `make` produced a fresh
  `output/images/sdcard.img` (244 MB) with no new warnings.
- Remaining: hardware verification (input device appears, `evtest` shows
  coordinate events) — needs a human with the device and serial console.

### 2026-12-05 — hardware verification

- `evtest` enumerates an `mxs-lradc-ts` input device on the running
  system — the binding chain works end-to-end on hardware.
- The human checklist's touchscreen item was checked off the same day;
  treat tap/calibration verification as covered unless coordinates are
  ever seen scrambled (then file a calibration issue).

### 2026-12-05 — fully verified, resolved

- Human confirmed taps register coordinates and the device is interactive —
  no calibration transform needed. All acceptance criteria met; ticket
  resolved.