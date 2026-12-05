# 19: wait_for_device can hang indefinitely on a half-open ssh

**What to build:** After triggering the reboot, the update script must
detect the device coming back without manual intervention.

**Blocked by:** none

**Status:** fix committed (SSH_OPTS bounds every probe); hardware
verification pending next cycle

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