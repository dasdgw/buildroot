# Handoff: Ticket 03 — audible speaker playback (amp enable)
> **Superseded:** ticket 03 is complete (commit 7e08b3c75f, amp enable
> via gpio hog). This handoff is kept only as historical context.

State: branch `chumby-audio`, HEAD `f1b1b89eeb` (ticket 02 committed).
Ticket 03 file: `.scratch/chumby-audio/issues/03-audible-speaker-playback.md` (`Status: claimed`).
Tickets 01/02 are done and committed; do not re-open them.

## ESTABLISHED FACTS — do NOT re-investigate, do NOT re-grep

These were verified against source this session. Trust them.

1. **Amp polarity (from barebox, authoritative):**
   `/tmp/bb/arch/arm/boards/chumby_falconwing/falconwing.c` ~line 195 sets
   `GPMI_D08_GPIO | GPIO_OUT | GPIO_VALUE(0)` with comment "disable the audio
   amplifier". So: **GPIO0.8 low = amp off, high = amp on**. Drive it HIGH.
   (DTS header comment agrees: "GMPI_D08 - CPU AUD ENA - gpio0.8 - sound amp
   shutdown active low".)

2. **Pin mux:** `MX23_PAD_GPMI_D08__GPIO_0_8` = 0x0083 in
   `arch/arm/boot/dts/nxp/mxs/imx23-pinfunc.h`. SSP1 also muxes D08 but is not
   enabled on Chumby — no conflict.

3. **Hog mechanism in 6.6 (verified in /tmp/vendor kernel tree):**
   - `drivers/pinctrl/freescale/pinctrl-mxs.c` has ZERO "hog" handling
     (grep exit=1). It only parses `fsl,pinmux-ids` groups.
   - `drivers/gpio/gpiolib-of.c:of_gpiochip_scan_gpios()` scans **child nodes
     of the gpio-controller node** (`gpio@0`/`gpio@1` under `pinctrl@80018000`)
     for a `gpio-hog` property. `of_parse_own_gpio()` then requires a
     `gpios = <id flags>` property plus `input` / `output-low` / `output-high`.
   - Consequence: the existing `hog_pins_a` node under `pinctrl@80018000`
     (with `gpio-hog; output-high;` but no `gpios` property, and not a child of
     `gpio@0`) is **mux-only in 6.6 — its output-high never takes effect**.
     This means the hub pwr/nreset hogs are likely dead too. That is a
     **separate concern — do not fix it in ticket 03**; note it as a possible
     follow-up issue if time permits.

4. **gpio node structure** (`imx23.dtsi` lines ~112–130): `gpio0: gpio@0` and
   `gpio1: gpio@1` are children of `pinctrl@80018000`, both
   `#gpio-cells = <2>`, labeled `gpio0`/`gpio1`.

5. **Audio driver kcontrols exist** (`dac_get_volsw`/`put_volsw`, capture
   switches, ADC/Mic PGA) — volume via standard ALSA mixer works, no extra
   code needed. alsa-utils/aumix/ffmpeg already in rootfs.

6. **Build gotchas:**
   - Use plain `make chumby_defconfig` (NOT `make O=output ...` — this fork
     writes `.config` at repo root otherwise).
   - Kernel source for patch testing: `output/build/linux-custom/`.
   - After changing kernel tarball URL: `make linux-dirclean` first.
   - Reference patches: `/tmp/xaelsouth/board/freescale/common/patches/linux/6.6.143/`.
   - Patched vendor tree: `/tmp/vendor` (6.6.143 + 15 audio patches, git repo).
   - `/tmp` gets cleared sometimes; re-download/re-clone if paths are missing.
   - Avoid whole-tree `git add -A` commits in /tmp (user called this a doom loop).

## THE DECIDED MECHANISM (ticket 03 implementation)

Edit `board/chumby/patches/linux/0002-add-chumby-falconwing-device-tree.patch`
(the patch that creates `arch/arm/boot/dts/nxp/mxs/imx23-chumby.dts`):

1. Add a proper gpio-hog **child of `&gpio0`** — use a DT overlay/append in the
   chumby dts, e.g. add to the chumby dts:

   ```
   &gpio0 {
       amp_en_hog: amp-en-hog {
           gpio-hog;
           gpios = <8 GPIO_ACTIVE_HIGH>;
           output-high;
           line-name = "cpu-aud-ena";
       };
   };
   ```

   (`GPIO_ACTIVE_HIGH` comes from `dt-bindings/gpio/gpio.h` — check whether
   imx23.dtsi/chumby dts already includes it; if not, add the include or use
   the raw value `0` for the flags cell.)

2. Mux the pad: add `MX23_PAD_GPMI_D08__GPIO_0_8 /* CPU AUD ENA */` to the
   existing `hog_pins_a` `fsl,pinmux-ids` list (that group IS applied as the
   pinctrl controller's default state, so the mux happens even though the
   hog's output-high there is inert — the value is set by the new `&gpio0`
   hog instead).

3. Update the DTS header comment block if it says anything misleading about
   the amp line.

## REMAINING STEPS (mechanical, in order)

1. Make the two edits above in the 0002 patch file (remember: every added line
   in the patch body is prefixed with `+`, and the file is a git-format-style
   patch creating a new file).
2. Rebuild: `make linux-dirclean && make` (or the established build
   invocation used for tickets 01/02 — check issue 01/02 comments for the
   exact command). Verify:
   - kernel builds,
   - `imx23-chumby.dtb` compiles,
   - DTB contains the hog node (e.g. `strings imx23-chumby.dtb | grep -i amp`
     or dtc dump),
   - full `output/images/sdcard.img` builds.
3. Update `.scratch/chumby-audio/issues/03-audible-speaker-playback.md`:
   set `Status: ready-for-human`, add a Comments section documenting the
   commit, the mechanism, and the on-device checklist for the user:
   - `aplay` a wav → audible from speaker
   - volume via `alsamixer`/`amixer` standard controls
   - amp line stays enabled across reboot (hog is applied at gpio chip probe)
4. Commit on `chumby-audio` (author `dasdgw <michifrank2@gmx.de>`), message
   style: follow the last two commits (`kernel: ...`).
5. Run `/code-review` over the integration branch (since `master` =
   `9b80fe95ca`), fix anything it flags.
6. Resolve/verify all three ticket files per `docs/agents/issue-tracker.md`
   conventions; report the integration branch to the user.

## Context notes

- Untracked-but-intentionally-uncommitted: `.scratch/`, `GLOSSARY.md`,
  `docs/adr/`, `.pi/`. Stray backups exist (`.config.x86.bak`,
  `configs/chumby_toolchain_defconfig*.bak`) — leave them alone.
- ADR-0001: kernel bump + audio land together; adopted patches carry xaelsouth
  (Michal Ulianko) attribution — already done for tickets 01/02; ticket 03 is
  our own DTS work, no attribution needed.
- Hardware validation is impossible for the agent; image build is the local
  seam. On-device checklists stay for the user.
- `LD_LIBRARY_PATH` must not contain the cwd (user fixed it to
  `/usr/local/cuda/lib64`).
