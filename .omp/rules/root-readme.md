---
description: The README — the project's front page, kept true to the code; its pictures in docs/ are rendered from the app's own views (make snapshots), never drawn by hand
globs:
      - README.md
      - docs/**
      - app/macos/CoreTests/Snapshots/**
alwaysApply: false
---

# README

`README.md` is the first thing a visitor reads. Everything it says is a claim
about the code, so it changes in the same change as the code it describes.

## Pictures Are Made, Not Drawn

`make snapshots` renders `docs/window.png`, `docs/widgets-light.png` and
`docs/widgets-dark.png` from the real window and widget views over a made-up
configuration. After a change to either, regenerate them with the change. They
show no real shared folder, no user's own keys and no device identifier.

## What `check-readme` Holds

| Claim | Fails when |
|---|---|
| Links resolve | a relative link or image names a file that does not exist |
| Commands exist | a `make <target>` written as code is not a Makefile target |
| `docs/` is the README's | a file in `docs/` is not shown, or a picture comes from elsewhere |
| It opens with the app | `docs/window.png` is not shown before the first `##` section |

## Never Do These

- Change a command or a path without the README line that names it
- Edit or hand-draw a picture in `docs/` — regenerate it
- Replace a rendered picture with a screenshot of the user's own setup
