# 20: regression coverage for the hush-quoting trap

**What to build:** committed regression coverage that pins the two
behaviors which, combined, broke the original A/B slot selection — so
nobody reintroduces unquoted expansions in chumby shell scripts, and a
future u-boot change to `cmd/test.c` can't silently alter slot
semantics.

**Blocked by:** none

**Status:** resolved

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

## Seam decision (settled 2026-12, agreed with maintainer: A + C, B as documentation)

All tests live in `board/chumby/`.

- **Seam A (executable):** `board/chumby/test-shell-quoting.sh` — runs
  the real BusyBox shell and pins that an unquoted empty expansion
  drops the word (argc 0 vs 1) and that a mangled `[ ... ]` never
  yields the clean FALSE the quoted form gives. Prefers
  `qemu-arm` + `output/target/bin/busybox` (the exact device shell),
  falls back to a host `busybox` with an ash/hush applet.
- **Seam B (documentation only):** the lost `/tmp/ab-debug/test_harness.c`
  is reconstructed as `board/chumby/u-boot-test-harness.c` (verbatim
  `do_test()` + `op_adv` from `cmd/test.c`, host-compilable stubs),
  and the trap is written up in ADR 0002 with verified results. Not
  wired into any test run — it documents u-boot-side semantics that
  this repo cannot execute.
- **Seam C (executable):** `board/chumby/lint-script-quoting.sh` —
  rejects unquoted expansions in single-bracket `[` / `test` contexts
  in `board/chumby/*.sh` and `rootfs-overlay/etc/init.d/*`. `[[ ]]`
  is out of scope: it is bash-only (desk-side scripts) and does not
  word-split, so it fails loudly instead of silently.

## Factual correction (found while implementing)

The background above says "BusyBox hush"; the shells involved are
actually two different ones:

- The A/B breakage happened inside **u-boot's own hush**
  (`u-boot-fork/common/cli_hush.c`, `done_word: "true null, ignored"`)
  running the `ab_slot_select` env script, combined with u-boot's
  `test` builtin (`cmd/test.c`). Both root causes are u-boot-side.
- The **device** runs BusyBox **ash** (`bin/sh` → ash; no `CONFIG_HUSH`
  in the buildroot config). BusyBox ash drops unquoted empty words the
  same way (POSIX word splitting), but its `test` builtin mostly fails
  loudly (exit 2, "unknown operand") — with exceptions: a mangled
  `test -z` alone exits 0 (TRUE), the same silent-wrong-answer shape
  as u-boot. Seam A pins the ash behavior that actually ships.

## Implementation notes (2026-12)

Delivered:

- `board/chumby/test-shell-quoting.sh` — seam A, green against host
  busybox ash; prefers the device binary via qemu-arm when available.
- `board/chumby/lint-script-quoting.sh` — seam C; went red on
  S41wifi (4 unquoted expansions in `[` contexts), fixed there, and
  self-checked against injected violations. Exempts `[[ ]]` (bash-only,
  no word splitting) and `$((...))` arithmetic.
- `board/chumby/u-boot-test-harness.c` — seam B, reconstructed from
  the ticket description (the /tmp original is gone); `do_test()`
  verbatim, compiles clean with -Wall -Wextra, results verified.
- `docs/adr/0002-quote-all-expansions-in-test-contexts.md` — the trap
  in plain terms, verified semantics table, and the discipline rule.

Also found while running the suite: `test-update-chumby.sh` tests 1–4
have never been able to pass (pipefail vs. expected exit 1) — filed as
ticket 21, left untouched here.

## Verification

- The test(s) run and fail (red) if the pinned behavior changes.
- A ticket/note in the repo explains the trap in plain terms, so a
  future "simplification" of the quoting doesn't look safe.