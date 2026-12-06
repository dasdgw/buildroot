# 19: wait_for_device can hang indefinitely on a half-open ssh

**What to build:** After triggering the reboot, the update script must
detect the device coming back without manual intervention.

**Blocked by:** none

**Status:** resolved (fix committed e064f1a5e5; hardware-verified
2026-12-06 on cycle 4)

## Finding (2026-12-06)

During cycle 2b (A → B), after `trigger_reboot`, the script's
`wait_for_device` loop ran:

```
ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null root@chumby.local "echo ok"
```

That ssh process hung for **3+ minutes** while the board was already
up and a parallel ssh from the same shell worked instantly. Killing
the hung ssh let the loop retry and succeed immediately.

Likely cause: a half-open TCP connection (the reboot wiped the board's
state; something in the connect/keepalive path waits forever). The ssh
invocation has no `ConnectTimeout`, no `ServerAliveInterval`, and no
`BatchMode` — any of these would bound the wait.

## Suggested fix

Add to `SSH_OPTS` (or to the wait-loop ssh specifically):

```
-o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=3
```

so every probe fails within ~15 s instead of hanging.

## Verification

Pending: a cycle where the board reboots must show
`Device is back online.` within ~60 s without manual intervention.

**Verified 2026-12-06 (cycle 4, A → B):** full scripted update cycle
with the fixed SSH_OPTS. After `Reboot triggered.`, the wait loop
printed `Device is back online.` in ~50 s with zero manual
intervention and no hung ssh process. Post-reboot: slot=B,
`ab_unconfirmed=0`, `ab_boot_attempts=0`, WiFi up, watchdog petting.
Log: `/tmp/cycle4.log`.