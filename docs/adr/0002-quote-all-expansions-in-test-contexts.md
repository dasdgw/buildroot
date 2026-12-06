# Quote every expansion in test contexts

The A/B slot-selection breakage of 2026-12-05 was not one bug but two
behaviors combining. First, a shell that drops an unquoted `${var}`
entirely when it expands to nothing, so `test -z ${ab_boot_target}`
collapses to `test -z` and `test ${ab_unconfirmed} -eq 1` collapses to
`test -eq 1` — the argument count changes instead of the expression
comparing against an empty string. Second, a `test` builtin that
answers *malformed* expressions with TRUE instead of an error, so the
mangled guards didn't fail loudly — they confidently steered slot
selection down the wrong path. We decided to make quoting discipline
explicit and mechanically checked rather than relying on reviewers to
remember it.

## The trap in plain terms

An unquoted empty expansion is not "an empty argument" — the word
disappears. `test "$x" = A` with `x` empty compares `""` to `A` and
answers FALSE. `test $x = A` with `x` empty hands `test` the arguments
`= A` — a different question entirely. What that malformed question
answers depends on the implementation:

- **u-boot's `test` (cmd/test.c)**: no operator matched → `expr = 1` →
  inverted → returns 0 → **TRUE**. A mangled `test -eq 1` or
  `test = A` silently succeeds. (A mangled bare `test -z` hits the
  `argc < 3` guard and answers FALSE — wrong in the other direction.)
- **u-boot's hush (common/cli_hush.c)**: `done_word` with an empty,
  non-null word logs `true null, ignored` and drops it — this is how
  the mangled argv sequences above ever reach `test`.
- **BusyBox ash (the device shell)**: drops the word the same way
  (POSIX word splitting), and its `test` mostly fails loudly
  (exit 2, "unknown operand") — but a mangled bare `test -z` exits 0
  (TRUE), and `[ ! -f $x ]` with empty `x` mangles to `[ ! -f ]`,
  which checks the string `-f` and answers FALSE instead of TRUE.

Note the shells involved: the original breakage was inside u-boot's
own hush running the `ab_slot_select` env script; the device's init
scripts run BusyBox **ash** (there is no hush in the buildroot config).
Both drop unquoted empty words; both can answer a mangled test with a
confident wrong answer.

## Verified semantics (2026-12)

`board/chumby/u-boot-test-harness.c` reconstructs the lost
`/tmp/ab-debug/test_harness.c` from the debug session: `do_test()` and
the `op_adv` table verbatim from u-boot `cmd/test.c`, host-compilable
stubs around them. Build and run:

    gcc -O2 -o u-boot-test-harness board/chumby/u-boot-test-harness.c
    ./u-boot-test-harness

Results (rc 0 = TRUE/success, rc 1 = FALSE/failure):

| argv (as hush feeds it)      | rc | meaning                  |
|-----------------------------|----|--------------------------|
| `test -z` (mangled)          | 1  | FALSE — argc < 3 guard   |
| `test -eq 1` (mangled)       | 0  | **TRUE** — no operator   |
| `test = A` (mangled)         | 0  | **TRUE** — no operator   |
| `test -ge 3` (mangled)       | 0  | **TRUE** — no operator   |
| `test -z ""` (quoted empty)  | 0  | TRUE — legitimately      |
| `test "" -eq 1` (quoted)     | 1  | FALSE — clean comparison |
| `test "" = A` (quoted)       | 1  | FALSE — clean comparison |

The BusyBox-ash side is pinned by `board/chumby/test-shell-quoting.sh`
(word dropping, and mangled-vs-quoted divergence for string and file
tests).

## Considered Options

- **Quote everything, enforce with a lint**: chosen — the lint
  (`board/chumby/lint-script-quoting.sh`) rejects unquoted expansions
  in single-bracket `[` / `test` contexts in `board/chumby/*.sh` and
  the init scripts. `[[ ]]` is exempt: it is bash-only (desk-side
  scripts) and does not word-split, so it fails loudly instead of
  silently.
- **Rely on code review**: rejected — the 2026-12 breakage passed
  review; the quoting looked equivalent to the eye.
- **Port the harness to a u-boot-side test**: rejected for now — it
  would pin semantics of a third-party codebase we only patch; the
  committed harness + this table document the same facts.

## Consequences

- Every `${var}` inside a single-bracket test or `test` command is
  quoted, even when "it can't be empty". An empty-but-impossible
  variable costs nothing; a dropped word changes the question.
- The lint runs over the board scripts and init scripts; new scripts
  in those locations are covered automatically.
- If u-boot's `cmd/test.c` or hush ever changes these semantics, the
  harness results above are the baseline to re-verify against.