# 12: update-chumby.sh has two fatal bugs that no test caught

**What to build:** The desk-side update script must actually complete an
update: verify the transferred rootfs against the right partition, and
copy both boot files without corrupting either.

**Blocked by:** none

**Status:** resolved (hardware verification pending ticket 06 drill)

## Finding (2026-12-06, pre-drill code review)

Two independent fatal bugs, both present since the script was first
committed (ticket 05, "stubbed tests" never exercised the real paths):

1. **`verify_rootfs` always fails.** The remote partition number was
   computed as `$((inactive_slot == 'A' ? 3 : 6))`. Single quotes are
   not valid inside bash arithmetic expansion — the substitution is a
   syntax error, `remote_sha` ends up empty, and every update dies at
   verification with `local=... remote=`.

2. **`copy_boot_files` corrupts the boot files.** It piped
   `cat "$BOOT_IMAGE" "$DTB_IMAGE"` (one concatenated stream) into one
   ssh session running two consecutive `cat >` commands. The first `cat`
   consumes the whole stream: `zImage` becomes zImage+dtb concatenated,
   and `imx23-chumby.dtb` becomes a 0-byte file. `verify_boot_contents`
   only checks file existence, so the empty dtb passes verification —
   the corruption surfaces only after the reboot (u-boot loads a
   0-byte dtb). The one-shot fallback would then mask the failure with
   a silent revert.

## Resolution

- `verify_rootfs` now picks the partition number with an explicit
  if/else (matching the script's existing style).
- `copy_boot_files` transfers each file through its own ssh pipe and
  checks every step (`|| die`) instead of swallowing errors with
  `2>/dev/null`.

Both fixes verified by `bash -n`; end-to-end confirmation comes with
the ticket 06 update-cycle drill.

Source: code review of `board/chumby/update-chumby.sh` before the
acceptance drill.