#!/bin/bash
#
# Build wrapper: run make, tee the full log to output/logs/build.log, and
# show only the tail (plus error lines on failure) so build spam stays out
# of the agent's context window. See HARDWARE.md.
#
# Usage: ./board/chumby/build.sh [make-target-or-args...]
#        (no args = make -j"$(nproc)")

set -uo pipefail
cd "$(dirname "$0")/../.."

LOG_DIR="output/logs"
LOG="$LOG_DIR/build.log"
mkdir -p "$LOG_DIR"

if [ "$#" -eq 0 ]; then
    set -- -j"$(nproc)"
fi

make "$@" 2>&1 | tee "$LOG"
status="${PIPESTATUS[0]}"

echo
echo "=== last 40 lines of $LOG ==="
tail -40 "$LOG"

if [ "$status" -ne 0 ]; then
    echo
    echo "=== error/failure lines (last 40 matches) ==="
    grep -inE "error|failed|fatal" "$LOG" | tail -40 || true
fi

exit "$status"
