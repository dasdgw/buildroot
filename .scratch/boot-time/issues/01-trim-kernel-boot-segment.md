# 01: Trim the kernel→init boot segment

**What to build:** Reduce the time from kernel start to `/sbin/init`
(currently ~4.7 s per device dmesg) without breaking anything that
matters: serial console, LCD, touchscreen, SD boot, USB host, kexec.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

**Context:** rcS-side delays are already handled (wait-delay reduced to
3 s, `ifup` backgrounded — commits f617382402, 15b6e0a009). The
remaining wall-clock budget is u-boot → kernel start plus the ~4.7 s
kernel segment. Measure before cutting: capture a full power-on serial
log and split the timeline into u-boot / kernel / rcS segments.

- [ ] Capture power-on-to-login serial log; record segment timings
- [ ] `dmesg | grep -iE "defer|timeout"` on device — find deferred
      probes or slow driver binds inside the kernel segment
- [ ] Evaluate dropping `CONFIG_NETCONSOLE=y` (and
      `CONFIG_NETCONSOLE_DYNAMIC`) from `board/chumby/chumby.kernel.config`
      unless netconsole is actively used — it is a boot-time network
      dependency for no visible benefit on this device
- [ ] Check u-boot env on device: `printenv bootdelay` (set to 0/1 if
      sitting at default), and whether image/signature verification
      (`u-boot.sb` in output) adds measurable time
- [ ] Re-verify boot to login prompt after any kernel config change

**Not in scope:** WiFi bind at ~13 s and `crng init done` at 80 s happen
after login is available and do not block anything — do not chase those.