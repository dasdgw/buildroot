# 21: test-update-chumby.sh tests 1–4 can never pass (pipefail)

**What to build:** make `board/chumby/test-update-chumby.sh` actually
exercise the failure paths it claims to test.

**Blocked by:** none

**Status:** needs-triage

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