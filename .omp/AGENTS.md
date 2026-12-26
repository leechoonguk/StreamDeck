# StreamDeck — Project Guide

## Overview

**스트림덱 (StreamDeck)** — a macOS menu bar app and widget that set up a Bluetooth
macro keypad with nine keys and two knobs. What each key and knob movement sends
(shortcuts, media keys, mouse actions) is stored **on the keypad**, on each of its
three pages, over USB; after that it works over Bluetooth without the app. Opening
apps, files and websites and running shortcuts needs the app: the keypad sends a
shortcut reserved for the control and the app has registered exactly that one. It
never listens to other keys, never posts keys and asks for no permission: an earlier
version intercepted the keys on the Mac and was rejected by the user. The keypad
(USB `1189:8890`, CH57x) cannot be read back.

| Part | Technology |
|---|---|
| App | Swift, AppKit menu bar item, SwiftUI window (`StreamDeck-macOS`) |
| Keypad | IOUSBHost: reports to the configuration interface, which no macOS driver takes |
| Widget | WidgetKit extension, sandboxed; shows the key map page by page |
| Sharing | JSON files in the App Group |

The harness was brought over from Juice and Roadie. Their release path (Sparkle,
GitHub releases, CI) was left out: this project has no public repository.

## Project Structure

```
Makefile                      the only entry point (rule://root-makefile)
README.md                     the front page, kept true to the code (rule://root-readme)
StreamDeck.app                the one build product, git-ignored
docs/                         the README's pictures (`make snapshots`)
app/macos/
  StreamDeck.xcodeproj        targets, signing, App Group (rule://app-macos-project)
  Shared/                     DeckModel, KeyStroke, MacStep, DeckPreset, SystemShortcut, SharedStore — compiled into the app and the widget
  StreamDeck-macOS/Core/      KeypadPackets, KeypadUSB, MacRunner, DeckController
  StreamDeck-macOS/UI/        DeckView, KeypadView, ControlEditor, StrokeEditor, MacStepsEditor, SymbolPicker
  StreamDeckWidget/           the WidgetKit extension
  CoreTests/                  SwiftPM: tests, streamdeck-icon, streamdeck-snapshots
.omp/                         rules/ hooks/ extensions/ skills/ (this harness)
```

What each layer may import and do is rule://app-native-boundary.

## Commands

| Need | Command |
|---|---|
| Unit gates while working | `make swift-check`, `make swift-test` |
| Build and run | `make run`; `make app-logs` to follow the app and the widget |
| The Mac's state (copies, widget, keypad, signing) | `make doctor` (read-only) |
| The window as a user drives it | `make app-smoke` (Accessibility; not in `verify`) |
| App icon, README pictures | `make app-icon`, `make snapshots` |
| One harness check | `make check-<name>` (listed by `make help`) |
| The whole gate | `make verify` — runs once, at commit, through `make commit` |
| Publish (only when asked) | `make commit m="type(scope): subject"`, `make push` |

The project keeps no build or temporary folder: the product is `StreamDeck.app` at
the root, everything else is built outside the tree. The bundle ids stay
`com.uk.deck` and `com.uk.deck.widget` (rule://app-macos-project).

## Rules (`.omp/rules/`)

Domain rules live in `.omp/rules/` and are **never** imported here. There are
exactly three delivery channels, and only one of them puts a rule body in front
of the model on its own:

| Channel | Frontmatter | What actually reaches the model |
|---|---|---|
| Rulebook | `description` + `globs` | Only the line `- <name> (<globs>): <description>`. The body is read on demand via `rule://<name>` |
| Always-apply | `alwaysApply: true` | Full body in every session's system prompt — capped at 2 rules by `check-omp-rules` |
| TTSR trigger | `condition` (regex) + `scope` + `interruptMode` | Full body injected the moment a matching stream appears — an edit is aborted before it lands |

**`globs` do not deliver anything.** Editing a file that matches a rule's globs
injects nothing: measured, and stated in the harness docs (`globs` "is not used
to automatically select rulebook rules"). On a TTSR rule, `globs` is only a path
gate. So a rulebook rule is documentation of an invariant that a hook enforces
mechanically — the enforcement is the hook (`make verify`), never the listing.

`RULES.md` (this directory, not `rules/`) is the sticky always-apply rule.

Naming: `<scope>-<name>.md` with scope `app-`, `omp-` or `root-` (e.g.
`app-native-boundary.md`); a rule whose globs span several top-level
directories omits the prefix (`tooling.md`). Adding a rule = creating the file
only; no `@rules/` entry here. Every rule maps to a hook in the `omp-hooks.md`
table. A TTSR trigger additionally needs `omp ttsr test` proof that it fires on
the construct and stays quiet on prose (`check-omp-rules` runs it).

## Development Workflow

Before applying a code pattern for the first time, look the API up in its current
documentation (**Context7**, `context7-mcp`): WidgetKit, App Intents, IOUSBHost,
SwiftUI.
