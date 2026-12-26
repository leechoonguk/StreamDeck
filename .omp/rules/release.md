---
description: Releases and in-app updates — Sparkle reads the public repository's latest GitHub release; make release builds, signs on this Mac and publishes, only when the user asks
globs:
      - .omp/hooks/lib/app-release.ts
      - app/macos/StreamDeck-macOS/Updater.swift
      - app/macos/StreamDeck-macOS/Info.plist
alwaysApply: false
---

# Release

The app updates itself from the GitHub Releases of `leechoonguk/StreamDeck`, as
Juice does: Sparkle (`Updater.swift`, menu item 업데이트 확인…) reads
`releases/latest/download/appcast.xml` once a day and when asked. Publishing a
release *is* shipping an update to every installed copy.

- **The repository stays public.** Installed copies download without logging in.
- **The version is in the Xcode project.** Raise `MARKETING_VERSION` and
  `CURRENT_PROJECT_VERSION` in all four configurations; Sparkle compares the second.
- **Built on this Mac only.** The Apple Development identity and the Sparkle key
  (keychain account `streamdeck`, public half in `SUPublicEDKey`) live here. Losing
  that key strands every installed copy: keep an exported copy offline.
- **Not notarized.** A first download is stopped by Gatekeeper and has to be
  allowed in System Settings; updates through Sparkle are not.

## Releasing

1. Commit and push (only when asked); the release refuses anything but a clean `origin/main`.
2. `make release DRY_RUN=1` runs every check and packages without publishing.
3. `make release`, only when the user asks for it in the current turn.
4. A release that harms users: `make unrelease v=vX.Y.Z`; otherwise ship the next version.

## Never Do These

- Publish a release the user did not ask for, or tag and upload by hand
- Generate a new Sparkle key while any copy is installed, or commit the private key
- Move or reuse a published tag
