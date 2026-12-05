# 10: S41wifi's CHANGEME check matches comment lines

**What to build:** The provisioning check in `S41wifi` must only look at
real configuration lines, so a provisioned `wpa_supplicant.conf` is not
mistaken for an unprovisioned one.

**Blocked by:** none

**Status:** resolved

## Finding (2026-12-05)

The board's `wpa_supplicant.conf` contained real credentials
(`ssid="Batcave"` + psk), yet every boot logged
`wifi: ... still has CHANGEME placeholders; skipping`. Cause: the file's
header comments mention `CHANGEME-SSID`/`CHANGEME-PASSPHRASE`, and
`grep -q CHANGEME $WPA_CONF` matched those comment lines. Association was
skipped forever — blocking the whole WiFi/update-cycle acceptance path.

## Resolution

`S41wifi` now filters comments before matching:

```sh
grep -v '^[[:space:]]*#' "$WPA_CONF" | grep -q CHANGEME
```

Hardware verification: see ticket 06 results.

Source: acceptance drill on Chumby One, serial log.