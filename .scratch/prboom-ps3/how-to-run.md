# Running prboom on the Chumby (with PS3 controller)

Status: validated on hardware 2025-12-05 (user-confirmed: pad works)

## Launch

```sh
/usr/games/prboom -width 320 -height 240 -config /root/.prboom/prboom.cfg
```

- `-config` is optional when running as root (prboom defaults to
  `$HOME/.prboom/prboom.cfg` on Linux anyway), but keep it explicit.
- For a quick controller smoke test, skip the title screen entirely:

```sh
/usr/games/prboom -width 320 -height 240 -config /root/.prboom/prboom.cfg -warp 1
```

`-warp 1` drops straight into E1M1. **Use this to test the controller** —
see "Attract mode" below.

## Config file: `/root/.prboom/prboom.cfg`

Only one setting is required (prboom 2.5.0 defaults to no joystick):

```
use_joystick 1
```

Button mapping defaults (`src/m_misc.c:546-552`) are already the right
DS3 sixaxis indices — no config needed unless remapping:

| variable      | default | DS3 button |
|---------------|---------|------------|
| `joyb_fire`   | 0       | A          |
| `joyb_strafe` | 1       | B          |
| `joyb_speed`  | 2       | X          |
| `joyb_use`    | 3       | Y          |

Dead config vars — do NOT set these, nothing consumes them:
`joy_left`, `joy_right`, `joy_up`, `joy_down`. The deadzone is hardcoded
in `src/SDL/i_joy.c` (axis must exceed 30000/32767 range).

Limitation: `I_PollJoystick` (`src/SDL/i_joy.c`) only reads buttons 0–3
and axes 0–1. L1/R1/L2/R2 (indices 4–7) can never be mapped. If full
mapping is ever needed: prboom-plus as a new Buildroot package.

## Attract mode (the "doesn't work" trap)

With no `-warp`, prboom sits on the title screen cycling
TITLEPIC (~11 s) → embedded `demo1` (full demo!) → blank page → repeat
(`D_StartTitle` → `demostates` table, `src/d_main.c`). During demo
playback `gamestate == GS_LEVEL`, and the control-panel popup requires
`gamestate == GS_DEMOSCREEN` (`src/g_game.c:698`), so **joystick input
is consumed and ignored**. Testing controls while watching the attract
demo always looks broken — it isn't. This cost a full debug cycle;
don't repeat it.

## Log-reading gotchas

- Piping through `2>&1 | tee` **doubles every LO_CONFIRM+ line**:
  `lprintf` echoes such messages to stdout and stderr when stdout is
  not a tty (`src/lprintf.c`, `cons_error_mask = -1-LO_INFO`). LO_INFO
  lines appear once. Not two processes — harmless.
- A healthy startup log shows:
  - ` default file: /root/.prboom/prboom.cfg` (config found)
  - `IWAD found: /usr/share/games/doom/doom1.wad` (from
    `BR2_PACKAGE_DOOM_WAD=y`; doom-wad installs the only copy there)
  - `I_InitJoystick : opened Sony PLAYSTATION(R)3 Controller`
- `Couldn't load MIDI from /tmp/prboom-music-*: Unrecognized music
  format` — **known issue, music never plays**. SDL_mixer can't parse
  prboom's music stream. Unrelated to the joystick; open if it matters.

## Kernel/device side (verified, do not re-investigate)

- `jstest /dev/input/js0` works: sixaxis driver, 6 axes, 17 buttons.
- SDL 1.2 joystick support present in rootfs; enumeration works under
  mdev without udevd.