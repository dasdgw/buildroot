#!/bin/bash
#
# Lint: reject unquoted expansions in single-bracket test contexts.
#
# Why: an unquoted ${var} that expands to nothing makes the shell drop
# the word entirely, so `test "$a" = A`-style expressions get mangled
# (argument count changes) instead of comparing against an empty
# string. On the device (BusyBox ash) a mangled `[ ... ]` usually exits
# 2 ("unknown operand") — a bug that only shows up at runtime — and a
# mangled `test -z` alone even exits 0 (TRUE). In u-boot's hush + test
# the same mangling evaluates TRUE silently (see ADR 0002). Quote
# every expansion in test contexts; there is never a reason not to.
#
# Scope: single-bracket `[` and the `test` command in
# board/chumby/*.sh and rootfs-overlay/etc/init.d/*.
# `[[ ]]` is deliberately out of scope: it is bash-only (desk-side
# scripts) and does not word-split, so an empty expansion there fails
# loudly instead of silently.
#
# Known limitations (heuristic, per-line):
#   - no continuation-line support (a `[` split across lines is missed)
#   - `ssh host test -f ...` with an unquoted remote command is flagged
#     even though the expansion is not a test operand
#
# Usage: board/chumby/lint-script-quoting.sh   (exit 0 = clean)

set -euo pipefail

cd "$(dirname "$0")"

files=( *.sh rootfs-overlay/etc/init.d/* )

rc=0
awk '
function is_ctx(masked) {
    # single-bracket test: "[ " with the bracket not part of "[["
    if (masked ~ /(^|[^[])\[[ \t]/) return 1
    # the test command as a word
    if (masked ~ /(^|[;&|( \t])test[ \t]/) return 1
    return 0
}
{
    line = $0
    sub(/^[ \t]+/, "", line)
    if (line == "" || line ~ /^#/) next

    # Pass 1: mask quoted spans, then decide if this is a test context.
    # Quoted content cannot contain a live test operator.
    masked = ""
    q = ""
    n = length(line)
    for (i = 1; i <= n; i++) {
        c = substr(line, i, 1)
        if (q != "") {
            if (c == q) q = ""
            continue
        }
        if (c == "\47" || c == "\"") { q = c; continue }
        masked = masked c
    }
    if (!is_ctx(masked)) next

    # Pass 2: scan the original line, quote-aware, and flag every
    # unquoted $ expansion. Arithmetic $((...)) is exempt: empty
    # operands there default to 0 instead of dropping words.
    viol = ""
    q = ""
    i = 1
    while (i <= n) {
        c = substr(line, i, 1)
        if (q != "") { if (c == q) q = ""; i++; continue }
        if (c == "\47" || c == "\"") { q = c; i++; continue }
        if (c != "$") { i++; continue }

        if (substr(line, i + 1, 2) == "((") {
            # arithmetic expansion: skip to the matching "))"
            d = 2; j = i + 3
            while (j <= n && d > 0) {
                cc = substr(line, j, 1)
                if (cc == "(") d++
                else if (cc == ")") d--
                j++
            }
            i = j
            continue
        }
        if (substr(line, i + 1, 1) == "(") {
            # command substitution: an empty result drops the word too
            viol = viol " $(...)"
            d = 1; j = i + 2; qq = ""
            while (j <= n && d > 0) {
                cc = substr(line, j, 1)
                if (qq != "") { if (cc == qq) qq = ""; j++; continue }
                if (cc == "\47" || cc == "\"") { qq = cc; j++; continue }
                if (cc == "(") d++
                else if (cc == ")") d--
                j++
            }
            i = j
            continue
        }
        if (substr(line, i + 1, 1) == "{") {
            # ${...} expansion: skip to the matching }
            d = 1; j = i + 2
            while (j <= n && d > 0) {
                cc = substr(line, j, 1)
                if (cc == "{") d++
                else if (cc == "}") d--
                j++
            }
            viol = viol " " substr(line, i, j - i)
            i = j
            continue
        }
        # $name or a single special parameter ($1, $@, $#, ...)
        e = i + 1
        while (e <= n && substr(line, e, 1) ~ /[A-Za-z0-9_]/) e++
        if (e == i + 1) {
            viol = viol " $" substr(line, i + 1, 1)
            i += 2
        } else {
            viol = viol " " substr(line, i, e - i)
            i = e
        }
    }
    if (viol != "") {
        printf "%s:%d: unquoted expansion in test context:%s\n", FILENAME, FNR, viol
        bad++
    }
}
END { exit (bad > 0 ? 1 : 0) }
' "${files[@]}" || rc=$?

if [ "$rc" -eq 0 ]; then
    echo "lint-script-quoting: OK (${#files[@]} files)"
fi
exit $rc