# How to run the remaining human-checklist items

Companion to `human-checklist.md`. All commands run on the Chumby One from
the serial console (root shell).

## Touchscreen (issue 05)

Driver side is done: `CONFIG_MFD_MXS_LRADC=y` and
`CONFIG_TOUCHSCREEN_MXS_LRADC=y` (built-in), and the DTS LRADC node binds
the `mxs-lradc-ts` driver. This should now just verify on hardware.

```sh
cat /proc/bus/input/devices   # look for a touchscreen entry
```

No entry → something regressed in the build; capture `dmesg | grep -i
lradc` and the device list before trying anything else.

```sh
evtest                        # pick the touchscreen event device, tap the screen
```

Coordinates appearing on tap = pass. If taps register but the coordinates
are scrambled or offset, LRADC touch often needs a userspace
calibration/transform — that's a separate concern; file a new issue rather
than hacking the DTS.

## Ralink WiFi dongle

The actual dongle is 148f:2573 (Ralink RT2573) — it binds to **`rt73usb`**,
not `rt2800usb`. Firmware `rt73.bin` and the module are both in the image;
modprobe autoloading works without udev. No wpa_supplicant/iw in the
rootfs, so the pass bar (per issue 01) is enumeration, not association.

```sh
# plug the dongle into a USB host port, then:
lsusb | grep 148f             # dongle enumerated
dmesg | tail -30              # rt73usb probe + rt73.bin firmware loaded
lsmod | grep -E "rt73|rt2x00" # modules autoloaded
ls /sys/class/net/            # wlan0 appears
ifconfig wlan0 up             # comes up without errors (NO-CARRIER is fine)
```

Association testing needs wpa_supplicant/wireless-tools — out of scope;
note the limitation instead of failing the item.

## kexec

Self-kexec (skips u-boot, jumps straight into a fresh kernel):

```sh
kexec -l /boot/zImage
kexec -e
```

Pass = system reboots into the same 6.6.143 kernel with no u-boot splash.
If kexec-tools errors about a missing device tree, capture the exact error
before trying anything else.

## Game audio (optional)

prboom is at /usr/games/prboom with doom1.wad and SDL_mixer present:

```sh
/usr/games/prboom   # audible music/SFX = pass
```

Or any WAV/MP3 copied to the SD card:

```sh
ffplay -autoexit /path/to/file
```

## Volume knob (issue 06)

The knob is a quadrature encoder on gpio2.7/2.8, muxed to GPIO and scanned
by the generic `rotary-encoder` driver (relative axis, REL_Y, gray
encoding, pull-ups on). Encoding/pull-ups were never verified on hardware,
so expect an experiment loop.

```sh
cat /proc/bus/input/devices   # look for a "rotary-encoder" entry
evtest                        # pick it, then turn the knob
```

Pass = ±1 `EV_REL`/`REL_Y` events per detent, direction matching rotation.

If it misbehaves, amend the `rotary-encoder` node in patch 0002 and rebuild:

- **No events at all** → check the pads actually toggle (measure voltage on
  gpio2.7/2.8 while turning); try `fsl,pull-up = <MXS_PULL_DISABLE>` in
  `rotary_pins_a` if the encoder drives the lines push-pull.
- **Erratic/jumpy counts** → try `rotary-encoder,encoding = "binary"`;
  if still bad, `rotary-encoder,steps-per-period = <2>` (half-period).
- **Direction inverted** → swap the two `gpios` entries (ROTARYB first).

Mapping knob turns to `amixer` volume is userspace work (e.g. a udev rule
calling `amixer sset 'DAC Playback Volume'`); alsa-utils is in the rootfs.

## Front buttons (issue 07)

Five vendor button pins are mapped in the `buttons` gpio-keys node
(active-low, 30 ms debounce, pull-ups on). The mapping is inferred from the
vendor `chumby_bend.c` source, not schematics, and only two physical
pushbutton elements exist per the iFixit teardown — so expect at most two
of the five keys to fire, and verify which is which.

```sh
cat /proc/bus/input/devices   # look for a gpio-keys device with 5 keys
evtest                        # pick it, press each physical button
```

Pass = key events for every physically present button, correct keycode
(Up/Down/Left/Right/Enter), and no spurious events over a minute or two
(pull-ups should keep unconnected pins inactive).

If a key fires on its own → drop that key's child node from `buttons` in
patch 0002. If a key's direction is wrong → swap its pin and note the
correction in the issue 07 Comments.

## amixer contents

Driver exposes "DAC Playback Volume" and "DAC Playback Switch".

```sh
amixer contents | grep -i dac          # kcontrols listed = pass
aplay somefile.wav &
amixer sset 'DAC Playback Volume' 20%  # quiet
amixer sset 'DAC Playback Volume' 90%  # loud again — audible change = pass
```