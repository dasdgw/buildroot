# 13: hand-edited patch header truncates the Chumby DTS on fresh builds

**What to build:** A fresh buildroot build (clean `output/build/linux-custom`)
must produce a complete, parseable `imx23-chumby.dts` and a working dtb.

**Blocked by:** none

**Status:** resolved (verified by clean rebuild)

## Finding (2026-12-06)

Commit `b898630f08` ("kernel: drop '/' from gpio-keys enter button label",
2026-12-05) edited
`board/chumby/patches/linux/0002-add-chumby-falconwing-device-tree.patch`
in place — replacing `label = "Bend/Enter";` with a comment block plus the
fixed label (net +3 lines) — but left the new-file hunk header at
`@@ -0,0 +1,381 @@` instead of `+1,384`.

`patch` trusts the header count, so on a fresh extraction the DTS was
silently truncated by its last 3 lines (closing braces for the gpio-keys
node) → `DTC ... imx23-chumby.dts:381.15-382.1 syntax error` → kernel
build failure.

The corruption stayed latent for a day because `.stamp_patched` made every
subsequent build reuse the old extracted tree (patched while the file was
still consistent). It only surfaced when the kernel tree was re-extracted
for the rt73usb power-save patch (0018). Corollary: the running board's dtb
also predates the label fix — dmesg still shows the
`__xlate_proc_name ... name 'Bend/Enter'` warning the commit meant to
eliminate.

## Resolution

Hunk header corrected to `@@ -0,0 +1,384 @@`; content verified to end with
the complete gpio-keys node and to carry `label = "Bend Enter";`. A clean
`make linux-dirclean && make` rebuild is the verification.

Prevention note: when hand-editing a `.patch` file, the `@@` line counts of
touched hunks must be updated; `patch --dry-run` against a pristine tree
catches mismatches before they ship.

Source: build failure during the 2026-12-06 rebuild.