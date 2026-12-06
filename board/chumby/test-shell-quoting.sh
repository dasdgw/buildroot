#!/bin/bash
#
# Characterization tests for the BusyBox shell quoting trap (ticket 20).
#
# The A/B slot-selection breakage (2026-12-05) came from two behaviors
# combining: an unquoted ${var} that expands to nothing makes the shell
# drop the word entirely, so `test "$a" = A`-style expressions get
# mangled (argument count changes) instead of comparing against an
# empty string. These tests pin the shell-side behavior on the shell
# that actually ships in the device image (BusyBox ash):
#
#   - an unquoted empty expansion drops the word (argc 0, not 1)
#   - a mangled `[ ... ]` never yields the clean FALSE that the
#     correctly quoted form gives — it diverges (error, or a silently
#     wrong answer; a mangled bare `test -z` even exits 0/TRUE)
#
# The u-boot side of the trap (u-boot's hush drops the word too, and
# u-boot's `test` builtin evaluates malformed expressions TRUE) is
# documented in docs/adr/0002-quote-all-expansions-in-test-contexts.md
# and characterized by u-boot-test-harness.c; this repo cannot execute
# u-boot, so those are documentation, not tests.
#
# Usage: board/chumby/test-shell-quoting.sh   (exit 0 = all pass)

set -u

ROOT=$(cd "$(dirname "$0")/../.." && pwd)

# Resolve the shell under test:
#   1. qemu-arm + output/target/bin/busybox — the exact binary in the image
#   2. host busybox with an ash (or hush) applet
SHELL_DESC=""
if command -v qemu-arm >/dev/null 2>&1 && [ -x "$ROOT/output/target/bin/busybox" ]; then
    SH=(qemu-arm -L "$ROOT/output/target" "$ROOT/output/target/bin/busybox" ash)
    SHELL_DESC="device busybox via qemu-arm"
elif command -v busybox >/dev/null 2>&1 && busybox --list 2>/dev/null | grep -qxE "ash|hush"; then
    # ash is what the device image ships; hush is an acceptable fallback
    SH=(busybox ash)
    busybox --list 2>/dev/null | grep -qx ash || SH=(busybox hush)
    SHELL_DESC="host busybox ($(busybox | head -1))"
else
    echo "test-shell-quoting: no BusyBox shell found." >&2
    echo "Install qemu-user + build the image (for the device shell)," >&2
    echo "or install busybox on the host." >&2
    exit 1
fi

fails=0

check() {
    # check <name> <expected> <actual>
    local name="$1" expected="$2" actual="$3"
    if [ "$expected" = "$actual" ]; then
        echo "  PASS: $name"
    else
        echo "  FAIL: $name (expected '$expected', got '$actual')"
        fails=$((fails + 1))
    fi
}

check_ne() {
    # check_ne <name> <value-a> <value-b> — assert the two differ
    local name="$1" a="$2" b="$3"
    if [ "$a" != "$b" ]; then
        echo "  PASS: $name"
    else
        echo "  FAIL: $name (both '$a' — mangled form matches quoted form)"
        fails=$((fails + 1))
    fi
}

# Run a script in the shell under test; report exit code / stdout.
sh_rc() { "${SH[@]}" -c "$1" >/dev/null 2>&1; echo $?; }
sh_out() { "${SH[@]}" -c "$1" 2>/dev/null; }

echo "Running shell-quoting tests against: $SHELL_DESC"

# --- word dropping -------------------------------------------------------
# The core behavior: an unquoted empty expansion produces no word at all.
check "unquoted empty expansion drops the word" \
    0 "$(sh_out 'EMPTY=; set -- $EMPTY; printf "%s" $#')"
check "quoted empty expansion keeps one empty word" \
    1 "$(sh_out 'set -- ""; printf "%s" $#')"

# --- string comparison ---------------------------------------------------
# Quoted: a clean FALSE. Unquoted: the expression is mangled to
# `[ = A ]` and must NOT come back as the same clean FALSE.
rc_quoted_eq=$(sh_rc 'EMPTY=; [ "$EMPTY" = A ]')
rc_mangled_eq=$(sh_rc 'EMPTY=; [ $EMPTY = A ]')
check "quoted empty compares cleanly (FALSE)" 1 "$rc_quoted_eq"
check_ne "mangled string test diverges from quoted" "$rc_quoted_eq" "$rc_mangled_eq"

# --- file test -----------------------------------------------------------
# Quoted: `[ ! -f "" ]` is TRUE (no such file). Mangled to `[ ! -f ]`
# the test checks the string "-f" instead and answers FALSE — a
# silently wrong answer, not an error.
rc_quoted_ft=$(sh_rc '[ ! -f "" ]')
rc_mangled_ft=$(sh_rc 'EMPTY=; [ ! -f $EMPTY ]')
check "quoted file test answers TRUE for missing file" 0 "$rc_quoted_ft"
check_ne "mangled file test diverges from quoted" "$rc_quoted_ft" "$rc_mangled_ft"

if [ "$fails" -eq 0 ]; then
    echo "All shell-quoting tests passed."
    exit 0
fi
echo "$fails test(s) failed."
exit 1