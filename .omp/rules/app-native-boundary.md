---
description: Layer boundary — logic in Core and Shared without SwiftUI, keys stored on the keypad over USB from Core only, nothing listens to or posts keys, the widget only shows the key map, app and widget share files
globs:
      - app/macos/Shared/*.swift
      - app/macos/StreamDeck-macOS/**/*.swift
      - app/macos/StreamDeckWidget/*.swift
      - app/macos/CoreTests/**/*.swift
alwaysApply: false
---

# App Native Boundary

## Layers

| Layer | Path | Holds |
|---|---|---|
| Shared | `app/macos/Shared/` | `DeckModel` (controls, actions, three pages, what is stored), `KeyStroke` (HID key codes), `MacStep` (what the Mac does), `DeckPreset` (suggested pages), `SystemShortcut` (macOS shortcuts as set on this Mac) and `SharedStore` (files in the App Group), compiled into the app and the widget |
| Core | `app/macos/StreamDeck-macOS/Core/` | `KeypadPackets` (action → reports), `KeypadUSB` (the configuration interface), `MacRunner` (reserved shortcuts, opening things), `Countdown` (the timer), `DeckController` (state, saving) |
| UI | `app/macos/StreamDeck-macOS/UI/`, `AppDelegate.swift`, `Updater.swift` | the window, the menu bar item and Sparkle (`rule://release`) |
| Widget | `app/macos/StreamDeckWidget/` | the WidgetKit extension: the key map, page by page |
| Core tests | `app/macos/CoreTests/` | the Swift Testing suite and the icon and snapshot tools |

## Conventions

- **Logic without SwiftUI.** `Shared/` and `Core/` import no SwiftUI, so
  `make swift-test` covers what can break; `UI/` draws it.
- **The keys live on the keypad.** Nothing here listens to keys or posts them: no
  event tap, no HID manager, no global monitor. Both need permissions over the
  whole Mac, and the user rejected that design.
- **What only the Mac can do goes through a reserved shortcut.** The keypad stores
  `Slot.signal`, `MacRunner` registers exactly the used ones with
  `RegisterEventHotKey`, and macOS reports only those. No permission is involved.
- **One undo.** Text boxes share the window's undo manager with the key map. A box
  that keeps its own steps (`TextEditor`) ends up showing another text than the key
  copies: use `PhraseEditor`, and let `DeckController` take typing as one step.
- **Usages end at 0x65.** The Bluetooth report descriptor allows no higher key, so
  F13 and above cannot be sent; a test holds every storable key to it.
- **One writer.** `IOKit` and `IOUSBHost` are imported only under `Core/`.
- **Write only what the user chose.** The keypad cannot be read back, so an
  overwritten setting is gone. A control without a binding is never written, the
  first overwrite is confirmed, and `KeypadUSB` refuses another report format.
- **The widget runs nothing.** It is sandboxed and shows the map.
- **The page in use is known only from a signal.** The keypad does not report its page;
  a press of a Mac action tells it, and the widget turns there. Shortcuts and media keys do not.
  Measured over USB: changing the page brought no report of its own, the configuration
  interface has no IN endpoint, and it refuses GET_REPORT. Not measured over Bluetooth.
- **App and widget share files, not defaults.** cfprefsd refuses a
  `UserDefaults(suiteName:)` shared with a sandboxed process, silently.
- **Protocol extensions only default declared requirements.** A method that exists
  only in the extension is statically dispatched: a conformer's own is not called.
- **The widget draws shapes, not controls.** WidgetKit and `ImageRenderer` cannot
  render `ProgressView`, `Toggle`, `Slider`, `TextField` or `Picker`.
- **Device facts are measured, not guessed.** Measured: the report format, the key
  numbering, a shortcut with modifiers, page 2, volume on knob 1 (the upper one),
  arrow keys on knob 2 and a reserved shortcut opening an app. From the reference
  tools only, unverified here: page 3, mouse, sequences and "off".

## Adding an Action

1. Add the case to `KeypadAction` in `Shared/DeckModel.swift` with its symbol and title.
2. Encode it in `Core/KeypadPackets.swift` with a test of its exact bytes.
3. Edit it in `UI/ControlEditor.swift`; run `make swift-check` and `make swift-test`.
4. Store it on the real keypad and press it before calling it done.

## Enforcement

`check-app-native-boundary` checks the conventions on code lines, except "write only
what the user chose" (pinned by tests) and measured device facts. It is dormant
(cause `absent`) without `app/macos/`.

## Never Do These

- Import SwiftUI in `Shared/` or `Core/`, or IOKit or IOUSBHost outside `Core/`
- Listen to keys, post keys, or ask for Input Monitoring or Accessibility
- Write a control the user did not choose, or save without being asked
- Share app ↔ widget state through `UserDefaults(suiteName:)`
