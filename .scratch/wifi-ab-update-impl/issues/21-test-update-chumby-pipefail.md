# 21: test-update-chumby.sh tests 1–4 can never pass (pipefail)

**What to build:** make `board/chumby/test-update-chumby.sh` actually
exercise the failure paths it claims to test.

**Blocked by:** none

**Status:** resolved

## Found while implementing ticket 20 (2026-12)

Tests 1–4 expect an error message from `update-chumby.sh` and then
`exit 1` via `die`. The test asserts with:

    if "$TEST_DIR/update-chumby.sh" 2>&1 | grep -q "not reachable"; then

under `set -euo pipefail`. When the script dies (exit 1), the pipeline
status is 1 even though grep matched — the `if` takes the FAIL branch
every time. Test 5 only passes because the success path exits 0.

Broken since the test was added (64593dbcca): `die`/`exit 1` and
`pipefail` were both present from the start.

## Fix sketch

Capture output before matching, e.g.

    out=$("$TEST_DIR/update-chumby.sh" 2>&1 || true)
    if echo "$out" | grep -q "not reachable"; then

or drop `pipefail` from the test script. Either way, add a run of the
whole suite to whatever invokes these tests so this can't rot again.

## Implementation notes (2026-12)

Delivered:

- Capture-before-match in all five tests (the ticket's sketch, applied
  uniformly rather than to 1–4 only), with a header comment explaining
  why piping into grep is forbidden here.
- `board/chumby/run-tests.sh` — runs lint + both test scripts + the
  u-boot C harness (when gcc exists). Nothing invoked these tests
  before; that is why the breakage survived.

Three more latent bugs surfaced once the suite could actually run past
test 1 (test 5 had never executed before):

1. Test 5's fake remote hash (`abc123`) never matched the local
   sha256 of the image, so verification legitimately died. The shim now
   returns the real sha256 of the test image, computed in the test.
2. Test 5's shim `test -f` branch also matched the multi-line
   boot-check command, and the post-reboot slot query still answered
   `A` while the script expects `B`. The shim now has a `boot-check`
   branch and answers from a reboot marker file.
3. Tests 1–4 invoked `update-chumby.sh` with no arguments, so the
   default image paths resolved against the caller's cwd — the suite
   only worked from the repo root with a built `output/` tree. All
   tests now pass the fake images explicitly.

## Verification

- `board/chumby/run-tests.sh` exit 0 (lint, shell-quoting 6/6,
  update-chumby 5/5, C harness).
- Red confirmed before the fix: test 1 failed under the old pipeline
  form; each intermediate fix was verified against a real run.