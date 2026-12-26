---
description: Xcode project for the macOS app (StreamDeck) — every source in its target, team signing, one App Group, one shown name, a menu bar app that outlives its window and can reopen it, one product at the project root and no build directory
globs:
      - app/macos/StreamDeck.xcodeproj/project.pbxproj
      - app/macos/StreamDeck-macOS/Info.plist
      - app/macos/StreamDeck-macOS/AppDelegate.swift
      - app/macos/StreamDeckWidget/Info.plist
      - app/macos/**/*.entitlements
      - Makefile
alwaysApply: false
---

# App macOS Project

## Why This Is Checked

Everything here builds cleanly when it is wrong. An ad-hoc signature builds and
launches; a stale name builds; a delegate that quits with its window builds. Each
fails only at run time, on the Mac. The project file, the Info.plists and the
entitlements are therefore checked as files by `check-app-macos-project`.

## Targets and Trees

| Target | Tree | Product |
|---|---|---|
| `StreamDeck-macOS` | `app/macos/StreamDeck-macOS/` + `app/macos/Shared/` | `StreamDeck.app` — the menu bar app that stores the keys on the keypad |
| `StreamDeckWidget` | `app/macos/StreamDeckWidget/` + `app/macos/Shared/` | `StreamDeckWidget.appex` — the sandboxed widget embedded in the app |

`app/macos/CoreTests/` is a SwiftPM package (`make swift-test`,
`make app-icon`, `make snapshots`), not part of the Xcode
project; it reaches the sources through symlinks.

## Project Conventions

- **Every source is in its target.** A `.swift` under a target's tree has a
  `PBXFileReference`, a `PBXBuildFile` and an entry in that target's Sources
  phase; a file in `Shared/` is in both. A deleted file leaves no reference.
- **Signed by a team.** Every configuration that signs with entitlements names a
  `DEVELOPMENT_TEAM`. An ad-hoc signature costs the App Group its team prefix,
  and macOS then refuses the shared container without a prompt.
- **One App Group.** Both entitlements files and both Info.plists
  (`AppGroupIdentifier`) name the same `$(TeamIdentifierPrefix)deck`.
- **One shown name.** `CFBundleDisplayName` and `CFBundleName` are 스트림덱 in both
  Info.plists; `PRODUCT_NAME` is `StreamDeck`, the bundle's file name. The bundle
  ids `com.uk.deck` and `com.uk.deck.widget` predate the name and stay: macOS
  keys permissions, the shared folder and placed widgets by them.
- **A menu bar app outlives its window.** The delegate returns `false` from
  `applicationShouldTerminateAfterLastWindowClosed`.
- **The main window is the app's own.** AppDelegate owns an `NSWindow` and keeps
  it (`isReleasedWhenClosed = false`). SwiftUI drops a `Window(` scene once the
  user closes it, and the menu then opens nothing.
- **One product, no residue.** `make build` works in a temporary folder that it
  removes and leaves only `StreamDeck.app` at the project root (git-ignored).
  SwiftPM keeps its cache in the system's temporary folder. A build directory
  left behind is one more registered copy the widget host may choose.
- **One registered copy.** `make build` unregisters the copy in its temporary
  folder, `make run` every copy but the one at the root.

## Adding a New Native Source File

1. Create it in the tree of the target that compiles it (`Shared/` when both do)
   and register it in `project.pbxproj`; run `make check-app-macos-project`.
2. Run `make swift-check`; cover testable logic in `CoreTests/Tests/` and run
   `make swift-test`.
3. Run `make build` — the first gate that links the targets — then `make run`.

## Running on This Mac

- **`make doctor` first** when the app, the widget or a permission misbehaves. It
  is read-only: registered copies, the widget registration, the keypad, the
  signing identity and WWDR intermediate, `xcode-select -p`.
- **No permission.** The configuration interface has no macOS driver, so writing to
  it needs neither Input Monitoring nor System & App Protection Override. A change
  that asks for either is a design error (rule://app-native-boundary).
- **`make app-smoke`** drives the window through Accessibility: open from the menu
  bar item, close and reopen, opening size (saved frame, else 780×520 content),
  minimum (720×470 content). It needs a GUI session, so it is not in `verify`.
- **Never drive the GUI by screen coordinates** — a click lands on whichever
  window is there. Use an element's own action, or ask the user.
- **Editor diagnostics are not the gate.** SourceKit reads one file at a time;
  `make swift-check` compiles each tree as a whole.

## Enforcement

`check-app-macos-project` holds the conventions above except the last (the Mac's
own state, `make doctor`) by reading files; it builds nothing. It is dormant
(cause `absent`) without the Xcode project.

## Never Do These

- Add a `.swift` under `app/macos/` without registering it in its target
- Build with the team removed, or with a hardcoded team ID in an App Group
- Change a bundle id — every permission, learned key and placed widget is lost
- Rename the app in one Info.plist only
- Let the app terminate when its window closes, or release that window
- Run `xcodebuild` or SwiftPM outside the Makefile — each leaves a build directory
