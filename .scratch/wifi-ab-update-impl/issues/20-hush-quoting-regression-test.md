# 20: regression coverage for the hush-quoting trap

**What to build:** committed regression coverage that pins the two
behaviors which, combined, broke the original A/B slot selection — so
nobody reintroduces unquoted expansions in chumby shell scripts, and a
future u-boot change to `cmd/test.c` can't silently alter slot
semantics.

**Blocked by:** none

**Status:** ready-for-agent

## Background (2026-12-05 root cause)

The original A/B breakage had two compounding root causes:

1. **hush drops unquoted empty expansions.** In BusyBox hush, an
   unquoted `${var}` that expands to nothing removes the word entirely,
   so `test "$a" = "A"`-style expressions get mangled (argument count
   changes) instead of comparing against an empty string.
2. **u-boot's `test` builtin returns TRUE on malformed expressions.**
   A mangled expression doesn't fail loudly — it evaluates *true*,
   silently steering slot selection down the wrong path.

Together an empty env var in `ab_slot_select` produced a confident
wrong answer instead of an error. The fixed u-boot (`dasdgw/u-boot`,
`aa407b5d`, `include/configs/mx23_chumby.h`) quotes everything and
defaults all `ab_*` vars; the scripts in `board/chumby/` follow the
same discipline — but nothing in the repo enforces or documents it.

## Source material (on the host, not in the repo)

`/tmp/ab-debug/test_harness.c` — built during the 2026-12-05 debug
session. It contains the verbatim `do_test()` logic from u-boot
`cmd/test.c` and feeds it the argv sequences hush produces when
unquoted `${var}` expands to nothing, demonstrating that malformed
expressions exit 0 (TRUE). The file lives in `/tmp` on the host and
will be lost; capturing it (or an equivalent) is the point of this
ticket.

## Open design question (settle before writing tests)

Per `/tdd`, seams are agreed before tests are written. Candidates:

- **Seam A — hush behavior:** run the actual BusyBox hush from the
  buildroot toolchain with unquoted empty expansions and assert the
  word is dropped. Catches: shell/quoting discipline changes. Misses:
  u-boot-side changes.
- **Seam B — u-boot `test` semantics:** keep the C harness (or port it
  to a u-boot-side test) pinning that malformed expressions evaluate
  TRUE. Catches: u-boot `cmd/test.c` drift. Misses: script-side
  regressions.
- **Seam C — script lint:** a check over `board/chumby/*.sh` and
  `rootfs-overlay/etc/init.d/*` rejecting unquoted expansions in
  `test`/`if` contexts. Catches: the actual mistake class in our own
  code. Misses: the underlying shell/u-boot behaviors.

Decide which seams (probably A + C, with B as documentation) and where
the test lives (`board/chumby/` vs a test dir), and record the
decision here before implementing.

## Verification

- The test(s) run and fail (red) if the pinned behavior changes.
- A ticket/note in the repo explains the trap in plain terms, so a
  future "simplification" of the quoting doesn't look safe.