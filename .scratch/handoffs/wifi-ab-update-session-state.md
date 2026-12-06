# Handoff: Chumby A/B update — buildroot fork

Date: 2026-12 session (see git log for exact timestamps)
Repo: `/home/dasdgw/chumby/buildroot` (Buildroot fork for Chumby Falcon), branch `wifi-ab-update`
Feature tracker: `.scratch/wifi-ab-update-impl/` (conventions in `docs/agents/issue-tracker.md`)
Domain docs: `GLOSSARY.md`, ADRs in `docs/adr/`

## What just happened (this session)

Ticket 20 (hush-quoting regression coverage) is **resolved and committed**:

- `f5aed8b889` — regression coverage: `board/chumby/test-shell-quoting.sh`
  (Seam A), `board/chumby/lint-script-quoting.sh` (Seam C),
  `board/chumby/u-boot-test-harness.c` (Seam B, documentation),
  `docs/adr/0002-quote-all-expansions-in-test-contexts.md`, plus 4
  quoting fixes in `S41wifi` the lint found.
- `8c45c4d763` — tracker updates: ticket 20 seam decision + notes, new
  ticket 21.

Seam decision (settled with maintainer, recorded in ticket 20): A + C
executable, B documentation only; tests live in `board/chumby/`.

Key factual correction discovered while implementing (recorded in
ticket 20 and ADR 0002): the original A/B breakage was in **u-boot's
own hush** (`u-boot-fork/common/cli_hush.c`) + u-boot's `test`
builtin — not BusyBox hush. The device ships BusyBox **ash**
(`bin/sh` → ash; no `CONFIG_HUSH` in the buildroot config).

## What's next (proposed at end of session, awaiting maintainer go-ahead)

1. **Ticket 21** (`.scratch/wifi-ab-update-impl/issues/21-test-update-chumby-pipefail.md`,
   `needs-triage`): `board/chumby/test-update-chumby.sh` tests 1–4 have
   never been able to pass — `set -euo pipefail` makes the pipeline fail
   when the script under test dies (exit 1), even though grep matches.
   Fix sketch is in the ticket; small, agent-doable. Maintainer was
   asked "want me to start on 21?" — no answer yet.
2. **Ticket 06 acceptance drill** (`ready-for-human`): end-to-end
   hardware drill; also verifies the "hardware verification pending"
   fixes in tickets 15–18. Needs the maintainer with the device — not
   agent-doable.

## Environment facts (not in any artifact)

- Host busybox (`/usr/bin/busybox`, v1.36.1) has **ash but not hush**;
  `test-shell-quoting.sh` falls back to it. No `qemu-user` (qemu-arm)
  installed, so the device-binary path of that test is untested here.
- u-boot fork lives at `/home/dasdgw/chumby/u-boot-fork` (separate
  repo). Its built `u-boot`/`u-boot.sb` are ARM — **not runnable on
  this host**; that's why Seam B is documentation, not an executable
  test. Fixed u-boot env script: commit `aa407b5d`,
  `include/configs/mx23_chumby.h`.
- A buildroot tree exists at `output/` (target busybox is ARM
  musl, dynamically linked; `output/images/rootfs.tar` present).
- **Unrelated dirty worktree files — do not commit them**: modified
  `board/chumby/rootfs-overlay/etc/wpa_supplicant/wpa_supplicant.conf`
  (predates this session), `.config.x86.bak`, `.pi/`,
  `configs/chumby_toolchain_defconfig*.bak`, other `.scratch/` dirs.
- `docs/adr/0001-*.md` is untracked in git (predates this session);
  only 0002 was committed.

## Verification commands (all green as of end of session)

    ./board/chumby/lint-script-quoting.sh      # exit 0, 9 files
    ./board/chumby/test-shell-quoting.sh       # 6/6 PASS
    gcc -O2 -Wall -Wextra -o /tmp/uth board/chumby/u-boot-test-harness.c && /tmp/uth

`test-update-chumby.sh` fails tests 1–4 by design until ticket 21 is
fixed — that failure is expected, not a regression.

## Suggested skills

- **implement** — for ticket 21 (the pipefail fix); it carries the
  repo's commit conventions.
- **tdd** — at the pre-agreed seam for ticket 21 (the test harness is
  the seam; red = current pipefail failure, green = tests pass).
- **code-review** — after the ticket 21 change, reviewing since
  `8c45c4d763`.
- **handoff** — again if the session ends mid-work.

No sensitive information to redact in this handoff.