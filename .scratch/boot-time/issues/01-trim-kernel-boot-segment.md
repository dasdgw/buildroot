# 01: Trim the kernel→init boot segment

**What to build:** Reduce wall-clock time from power-on to `/sbin/init`
without breaking anything that matters: serial console, LCD,
touchscreen, SD boot, USB host, kexec. The kernel segment is currently
~4.7 s per device dmesg; the u-boot segment (before kernel start) is
also in budget, so a couple of checklist items below are u-boot-side.

**Blocked by:** None (can start immediately)

**Status:** resolved

**Context:** rcS-side delays are already handled (wait-delay reduced to
3 s, `ifup` backgrounded — commits f617382402, 15b6e0a009). The
remaining wall-clock budget is u-boot → kernel start plus the ~4.7 s
kernel segment. Measure before cutting: capture a full power-on serial
log and split the timeline into u-boot / kernel / rcS segments.

- [x] Capture power-on-to-login serial log; record segment timings
      (u-boot / kernel / rcS) — **done**: three timestamped serial
      captures over `/dev/ttyUSB0` (SSH-triggered reboots; the u-boot
      path is identical to a power-on reset on this board). Full
      breakdown in Results below.
- [x] `dmesg | grep -iE "defer|timeout"` on device — **no deferred
      probes found**. Timestamp-diff instead surfaced two real items:
      a ~0.27 s unexplained gap (console enabled → SCSI init) and a
      false-positive WARN stack trace in `mxs_lradc_ts_probe` (~0.2 s of
      serial per boot) — see Results.
- [x] Check kernel console loglevel / `quiet` — cmdline carries `debug`
      (console_loglevel 10 vs default 7); only KERN_DEBUG output is
      affected, so the win is modest and it trades away debug output.
      Left in place; decision flagged for the maintainer (Results).
- [x] Confirm what init actually runs — busybox sysvinit `rcS` (PID 1).
      S41wifi is already backgrounded; S42slot-confirm is two
      `fw_printenv` calls + two `fw_setenv` calls, no sleeps. Nothing
      serial runs before `getty`.
- [x] Evaluate dropping `CONFIG_NETCONSOLE=y` (and
      `CONFIG_NETCONSOLE_DYNAMIC`) — **dropped**: no target configured
      (`/sys/kernel/config/netconsole/` empty, `oops_only=N`), nothing in
      `/etc` on device, nothing in the repo. Removed from
      `board/chumby/chumby.kernel.config`, rebuilt, deployed via
      `update-chumby.sh`, verified absent from dmesg.
- [x] Check u-boot env on device — `bootdelay=3` was the single biggest
      win: set to 1 at runtime via `fw_setenv` (ticket-sanctioned 0/1;
      1 keeps a serial escape hatch) and fixed at source in the u-boot
      fork (commit `2ac0b0b7`, **push + defconfig pin bump pending** —
      no GitHub credentials on this desk). No runtime image/signature
      verification in the env: `bootcmd` ext4loads zImage/dtb directly,
      no `verify`/`sig` variables — nothing to cut there.
- [x] Re-verify boot to login prompt after any kernel config change —
      device rebooted into Slot A, `getty` on console, slot confirmed
      (`ab_unconfirmed=0`), SSH reachable.

**Done when:** the serial log is captured with segment timings recorded;
the NETCONSOLE decision is made (applied or documented with rationale);
u-boot env is checked; and boot is re-verified to a login prompt. Any
config changes made must not regress serial console, LCD, touchscreen,
SD boot, USB host, or kexec. If measurements show no cheap wins remain,
recording that finding is a valid outcome — don't chase speculative cuts.

**Not in scope:** WiFi bind at ~13 s and `crng init done` at 80 s happen
after login is available and do not block anything — do not chase those.

## Results (2026-12-06, SSH + dmesg + serial captures)

### Measurements

Kernel segment (kernel start → `Run /sbin/init`), from dmesg timestamps:

| Boot | Kernel | Segment |
| ---- | ------ | ------- |
| before (Slot B) | 6.6.143, netconsole in | 3.27 s |
| after (Slot A) | 6.6.143, netconsole out | 2.79 s |

The ticket's "~4.7 s" figure did not reproduce on either boot — the
measured kernel segment is 2.8–3.3 s.

### Serial capture: the u-boot segment and the real headline

Timestamped serial captures (three reboots) split the power-on → kernel
segment:

| Stage | XZ kernel | LZO kernel |
| ----- | --------- | ---------- |
| reset → u-boot banner | ~21 ms | ~21 ms |
| u-boot init + net probe + countdown (delay=1) | ~1.3 s | ~1.3 s |
| zImage ext4load from SD | 1.47 s (4.27 MB @ 2.8 MiB/s) | 2.18 s (6.63 MB @ 2.9 MiB/s) |
| dtb load | 0.17 s | 0.17 s |
| **"Starting kernel" → first kernel output** | **5.77 s** | **0.94 s** |

**The headline finding: XZ decompression costs ~5.8 s of every boot** —
more than double the entire kernel runtime segment. The 4.27 MB zImage
decompresses to an 11.6 MB Image on a 454 MHz ARM926EJ-S with the
decompressor's cache-less early-boot path; the kernel's XZ decoder is
~5× faster than busybox xz on this CPU (28 s for the same data), but
still seconds. This is why the ticket's "~4.7 s" figure may have looked
small: it likely measured kernel runtime only, not the decompression
tail.

### Wins shipped

- **Kernel compression XZ → LZO** (`CONFIG_KERNEL_LZO` in
  `board/chumby/chumby.kernel.config` + `BR2_LINUX_KERNEL_LZO` in
  `configs/chumby_defconfig`): decompression 5.77 s → 0.94 s. The larger
  image (6.63 MB vs 4.27 MB) costs +0.71 s of SD read time at 2.9 MiB/s —
  **net ~4.1 s saved**. Deployed to Slot B, rebooted, verified: no new
  dmesg warnings, getty up, touchscreen/buttons/rotary registered,
  `run-tests.sh` passes.
- **u-boot countdown 3 s → 1 s** (~2 s saved; runtime `fw_setenv` on the
  live device + source fix in the u-boot fork)
- **netconsole dropped** (small: init + console registration only, as
  predicted — but it also removes a boot-time network dependency surface)

Cumulative effect on power-on → `Run /sbin/init`: roughly **12.7 s →
7.6 s** (original XZ+delay-3 config vs LZO+delay-1), i.e. ~5 s off the
wall-clock boot.

### Findings not acted on (need maintainer decisions)

1. **`mxs_lradc_ts_probe` WARN, ~0.2 s of serial per boot.** False
   positive, fully traced: the MFD driver (`drivers/mfd/mxs-lradc.c`)
   encodes DT interrupt *indices* as resource `start` values
   (`TS_IRQ=0`, `CH6=7`, `CH7=8`), and `mfd_add_device` copies them
   through with `irq_base=0`. Index 0 is a legitimate DT interrupt index
   here, but `__platform_get_irq_byname` WARNs on `start == 0` — and
   patch `0014-mxs-builtin-audio-platform-allow-virtual-irqs` (vendored)
   already made that check non-fatal, leaving the WARN as pure noise.
   The touchscreen works (`/proc/interrupts` shows IRQs 36/43/44
   registered correctly). A fix means either downgrading that WARN
   further in platform.c (affects all drivers) or reworking the
   MFD/ts IRQ plumbing (invasive); needs a judgment call, not a drive-by.
2. **`debug` in u-boot `mmcargs`** sets console_loglevel 10 vs default 7.
   Only KERN_DEBUG messages hit the serial, so the saving is modest and
   the cost is losing debug output on a device whose whole workflow is
   serial/SSH debugging. Left in place deliberately.
3. **Unexplained ~0.27 s gap** between `printk: console enabled` (0.27 s)
   and `SCSI subsystem initialized` (0.54 s), present on both boots.
   Needs ftrace/bootgraph to attribute; not worth it before the cheap
   wins above are exhausted.

### Follow-ups worth filing

- Push u-boot fork commit `2ac0b0b7` (bootdelay 1) to `dasdgw/u-boot` and
  bump `BR2_TARGET_UBOOT_CUSTOM_REPO_VERSION` in `chumby_defconfig` —
  until then a full card reflash resets bootdelay to 3 (genimage stages
  `uboot-env.bin` from compiled-in defaults).
- ~~Decide on the `mxs_lradc_ts` WARN fix~~ — filed as ticket 02
  (`.scratch/boot-time/issues/02-mxs-lradc-ts-warn.md`).
- Optional: the residual 0.94 s LZO gap (vs ~0.1–0.2 s expected for LZO
decompression alone) may hide a fixed early-boot cost — ftrace/bootgraph
would attribute it, but the cheap wins are exhausted; low priority.

### Deployment note

- **Slot B**: LZO kernel, netconsole-free — live and confirmed.
- **Slot A**: previous XZ kernel, netconsole-free — fallback. The next
  `update-chumby.sh` run will write Slot A and flip back, syncing both
  slots to LZO.
- `update-chumby.sh` hash-verified the image before switching; slot
  confirmation cleared (`ab_unconfirmed=0`).

### Maintainer sign-off (2026-12-06)

- u-boot follow-up done: commit `2ac0b0b7` (bootdelay 1) pushed to
  `dasdgw/u-boot`, and `BR2_TARGET_UBOOT_CUSTOM_REPO_VERSION` in
  `chumby_defconfig` bumped to `2ac0b0b70f06daf54bef55181fb1ae1bc9967c87`.
  A full card reflash now keeps bootdelay at 1.
- `debug` in u-boot `mmcargs`: **keep**. Full debug output is worth the
  modest serial cost on a device whose workflow is serial/SSH debugging.
- Unexplained ~0.27 s gap (and the residual 0.94 s LZO tail): **accepted**,
  no further investigation. Not worth the ftrace/bootgraph work.
- Follow-up ticket 02 (mxs_lradc_ts WARN) resolved separately.
- Ticket resolved.