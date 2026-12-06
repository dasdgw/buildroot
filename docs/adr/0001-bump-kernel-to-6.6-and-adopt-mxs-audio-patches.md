# Bump kernel to 6.6.y and adopt the xaelsouth mxs-builtin-audio patch series

The i.MX233 built-in codec driver was never upstreamed; the only working
modern-kernel port is the `mxs-builtin-audio` series in the
`xaelsouth/buildroot` `feature/imx23` branch, written against Linux 6.6.y and
proven on the iMX233 EVK. We decided to bump from 5.16.3 to 6.6.y and adopt
that series (audio patches plus their clock/DT-binding dependencies) rather
than port the 2.6.35 vendor driver onto 5.16.3 ourselves.

## Considered Options

- **Stay on 5.16.3, backport only the audio subset**: rejected — the series
  depends on companion clock/DT-binding fixes tuned for 6.6; backporting down
  is unproven work nobody has done.
- **Switch to a vendor kernel (Olimex 2.6.35/3.x, clearwater falconwing)**:
  rejected — regresses kexec, cpufreq-dt, DRM/mxsfb, and everything else the
  current tree already validates; Olimex has no mainline audio driver at all.
- **USB audio dongle**: rejected as the primary path — sidesteps the built-in
  speaker, which is the point. Kept as fallback.

## Consequences

- Kernel config, DTS, and any 5.16-specific patches must be re-validated on
  6.6.y; the upgrade and the audio enablement land together, not separately.
- The adopted patches must carry attribution to xaelsouth in their headers.