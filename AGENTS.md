# AGENTS.md

## Project

This is a fork of Buildroot for the Chumby Falcon. Build with `chumby_defconfig`.

### Build & hardware access

Building, serial/ssh access to the device, power-cycling: see `board/chumby/HARDWARE.md`. Read it before rebuilding or touching hardware.

### Handoffs

Session handoffs go in `.scratch/handoffs/` (naming and rules in its README), not `/tmp`.

## Agent skills

### Issue tracker

Issues and specs live as markdown files under `.scratch/<feature>/`. See `docs/agents/issue-tracker.md`.

### Triage labels

Five canonical triage roles recorded as `Status:` lines in issue files: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: `GLOSSARY.md` at the repo root, ADRs in `docs/adr/`. See `docs/agents/domain.md`.
