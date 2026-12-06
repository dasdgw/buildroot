# Handoffs

Session handoffs for this repo live here — not in `/tmp` (which does not
survive cleanup; a handoff's helper scripts have already been lost this way).

Naming: `<feature>-<topic>.md` (e.g. `wifi-ab-update-ticket-21.md`).

A handoff should reference artifacts by path (specs, tickets, commits,
ADRs) instead of duplicating them, and record environment facts that live
in no artifact. If a fact is needed by every session, it belongs in
`board/chumby/HARDWARE.md` or `GLOSSARY.md`, not in a handoff.
