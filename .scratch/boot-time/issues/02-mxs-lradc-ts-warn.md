# 02: Silence the false-positive mxs_lradc_ts IRQ WARN

**What to build:** Eliminate the ~30-line `WARNING` stack trace printed
on every boot from `mxs_lradc_ts_probe` (~0.15–0.2 s of serial output
plus dmesg noise), without breaking the touchscreen, rotary encoder, or
buttons.

**Blocked by:** None (independent of ticket 01, which is complete)

**Status:** needs-triage

**Context:** Fully traced during ticket 01 (see its Results section).
The WARN is a false positive — the touchscreen works, the IRQs register
correctly (`/proc/interrupts` shows IRQs 36/43/44) — but it fires on
every boot:

```
[    1.970000] WARNING: CPU: 0 PID: 1 at drivers/base/platform.c:450
               __platform_get_irq_byname+0x74/0x90
```

## Mechanism

1. `drivers/mfd/mxs-lradc.c` builds the touchscreen MFD cell's IRQ
   resources from enum indices: `MX23_LRADC_TS_IRQ = 0`, so the resource
   named `"mxs-lradc-touchscreen"` gets `start = 0` (channel6/7 get
   7/8 and resolve without complaint).
2. `drivers/input/touchscreen/mxs-lradc-ts.c:674` calls
   `platform_get_irq_byname(pdev, "mxs-lradc-touchscreen")` and uses the
   returned value as a **DT interrupt index**:
   `virq = irq_of_parse_and_map(node, irq)`. Index 0 is legitimate here.
3. But `__platform_get_irq_byname` (`drivers/base/platform.c:450`)
   assumes resource `start` is a real IRQ number and warns on 0:
   `WARN(!r->start, "0 might be an invalid IRQ number\n")`.
4. Vendored patch `0014-mxs-builtin-audio-platform-allow-virtual-irqs`
   (board/chumby/patches/linux/) already made this check non-fatal —
   it returns `r->start` (0) instead of `-EINVAL` — precisely so the
   mxs-builtin-audio series can use index 0 as a virtual IRQ. The WARN
   itself was left in, so it now fires once per boot as pure noise that
   contradicts the patch series' own design decision.

A related second WARN site exists at `platform.c:236`
(`platform_get_irq_optional`), but it does not fire on this device.

## Options

- **(a) Downgrade the WARN locally (recommended).** New patch in
  `board/chumby/patches/linux/` (next number in the series) changing
  `WARN(!r->start, ...)` at platform.c:450 to `pr_debug` (or removing
  it). Consistent with the direction patch 0014 already took; ~0.2 s of
  serial and the whole stack trace disappear from every boot. Cost:
  other drivers that genuinely pass `start = 0` lose the warning — but
  in this tree the audio series intentionally does exactly that.
- **(b) Rework the mfd/touchscreen IRQ plumbing** so index 0 never
  reaches the WARN path. Invasive and risky: the driver's
  `irq_of_parse_and_map` indexing depends on these resource values, and
  changing them means touching the MFD cell setup and possibly the DTS.
  Not recommended unless (a) is rejected.
- **(c) Accept it (wontfix).** ~0.2 s per boot and one scary-looking
  stack trace in dmesg; defensible if the maintainer would rather not
  carry another local patch to core kernel code.

## Verification (for whichever option is chosen)

- [ ] No `WARNING` from `__platform_get_irq_byname` in dmesg after a
      reboot
- [ ] Touchscreen, rotary encoder, and buttons still work
      (IRQs 36/43/44 in `/proc/interrupts`; input events on the device)
- [ ] `board/chumby/run-tests.sh` passes
- [ ] Clean timestamped serial capture shows no WARN stack trace