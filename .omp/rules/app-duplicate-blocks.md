---
description: Duplicated block runs — the same run of lines twice in one app/ file means a botched rewrite, not a numbering problem
globs:
      - app/macos/Shared/*.swift
      - app/macos/StreamDeck-macOS/**/*.swift
      - app/macos/StreamDeckWidget/*.swift
alwaysApply: false
---

# App Duplicate Blocks

One file must state each thing once. When 24+ consecutive identical lines appear
twice in the same file (non-overlapping, at least 8 distinct non-blank lines in
the run), the file contains a **duplicated block** — the usual cause is a
full-file rewrite from stale content followed by partial edits layered on top.

## What To Do When It Fires

1. **Read the whole file first** — the two copies drifted, so decide which copy
   is current before touching anything.
2. **Delete one copy entirely.** Do not renumber, re-title or patch around the
   duplicate: every downstream symptom (a redeclared type, a doubled method)
   disappears with the copy.
3. Re-run `make check-app-duplicate-blocks` and confirm the file is clean.

## Enforcement

`make check-app-duplicate-blocks` scans `Shared/`, `StreamDeck-macOS/` and
`StreamDeckWidget/` under `app/macos/`. Data formats (plists, entitlements, the
Xcode project) are exempt — structural repetition is normal there.
