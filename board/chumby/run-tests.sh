#!/bin/bash
#
# Run every desk-side check in this directory (ticket 21).
#
# These checks used to be run ad-hoc only, which let
# test-update-chumby.sh rot: its failure-path tests were silently broken
# by pipefail from the day they were added because nothing ran the suite
# regularly. Run this before committing anything under board/chumby/.
#
# Usage: board/chumby/run-tests.sh   (exit 0 = all green)

set -euo pipefail
cd "$(dirname "$0")"

./lint-script-quoting.sh
./test-shell-quoting.sh
./test-update-chumby.sh

# The u-boot harness is documentation-only (this repo cannot execute
# u-boot; see ADR 0002), but it still must compile and pass where gcc
# exists.
if command -v gcc >/dev/null 2>&1; then
    echo "=== u-boot-test-harness.c ==="
    gcc -O2 -Wall -Wextra -o /tmp/u-boot-test-harness u-boot-test-harness.c
    /tmp/u-boot-test-harness
else
    echo "gcc not found; skipping u-boot-test-harness.c"
fi

echo "All checks passed."