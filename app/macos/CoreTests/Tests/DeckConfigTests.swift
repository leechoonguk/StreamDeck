import Foundation
import Testing

@testable import StreamDeckCore

struct DeckConfigTests {
  @Test func onlyChangedControlsAreWritten() {
    var config = DeckConfig()
    #expect(config.pending.isEmpty)
    config[1, .key2] = KeyBinding(action: .media(.mute))
    let slot = DeckConfig.Slot(page: 1, control: .key2)
    #expect(config.pending == [slot])
    config.markStored(slot, .media(.mute))
    #expect(config.pending.isEmpty)
    config[1, .key2]?.title = "조용히"
    #expect(config.pending.isEmpty)
    config[1, .key2]?.action = .off
    #expect(config.pending == [slot])
  }

  @Test func aControlLeftAloneIsNeverWritten() {
    var config = DeckConfig()
    config[0, .key1] = KeyBinding(action: .off)
    config[0, .key1] = nil
    #expect(config.pending.isEmpty)
  }

  @Test func aFileRoundTrips() throws {
    let store = SharedStore(
      directory: FileManager.default.temporaryDirectory.appendingPathComponent("streamdeck-test-\(UUID().uuidString)"))
    defer { try? FileManager.default.removeItem(at: store.directory) }
    var config = DeckConfig.example
    config[2, .knob1Left] = KeyBinding(action: .mouse(.wheelUp))
    config.markStored(DeckConfig.Slot(page: 0, control: .key1), .off)
    try store.write(config, as: SharedStore.mapFile)
    #expect(store.read(DeckConfig.self, from: SharedStore.mapFile) == config)
  }

  @Test func keyNamesAndCodesAreUnique() {
    #expect(Set(KeyStroke.keys.map(\.usage)).count == KeyStroke.keys.count)
    #expect(Set(KeyStroke.keys.map(\.macCode)).count == KeyStroke.keys.count)
    #expect(Set(KeyStroke.keys.map(\.name)).count == KeyStroke.keys.count)
    #expect(KeyStroke(modifiers: KeyStroke.shift | KeyStroke.command, usage: 33).label == "⇧⌘4")
  }

  /// Changing what the Mac does needs no USB: the keypad keeps sending the same signal.
  @Test func macActionsAreStoredOnce() {
    var config = DeckConfig()
    let slot = DeckConfig.Slot(page: 2, control: .knob2Right)
    config[2, .knob2Right] = KeyBinding(action: .mac([MacStep(kind: .url, value: "example.com")]))
    #expect(config.pending == [slot])
    config.markStored(slot, config[2, .knob2Right]!.action)
    #expect(config.stored(slot) == .keys([slot.signal]) && config.pending.isEmpty)
    config[2, .knob2Right]?.action = .mac([MacStep(kind: .shortcut, value: "불 끄기"), MacStep(kind: .timer, value: "5")])
    #expect(config.pending.isEmpty && config.macSteps.keys.contains(slot))
  }

  /// The Bluetooth report descriptor ends at usage 0x65.
  @Test func everythingStoredCanBeSentOverBluetooth() {
    let signals = DeckConfig.Slot.all.map(\.signal)
    #expect((signals + KeyStroke.keys.map { KeyStroke(usage: $0.usage) }).allSatisfy { $0.usage <= 0x65 })
    #expect(Set(signals.map { [$0.modifiers, $0.usage] }).count == 45)
    #expect(Set(DeckConfig.Slot.all.map(\.signalMacCode)).count == 15)
  }

  @Test func addressesGetAScheme() {
    #expect(MacStep(kind: .url, value: "example.com/a").url?.absoluteString == "https://example.com/a")
    #expect(MacStep(kind: .url, value: "http://example.com").url?.absoluteString == "http://example.com")
    #expect(MacStep(kind: .url, value: " ").url == nil)
  }

  @Test func clearingAPageTurnsEveryControlOff() {
    var config = DeckConfig()
    config.fill(page: 0, with: .basic)
    config.clear(pages: 1..<2)
    #expect(config[0, .key1] == DeckPreset.basic.bindings[.key1])
    #expect(ControlID.allCases.allSatisfy { config[1, $0]?.action == .off })
    #expect(config.pending.filter { $0.page == 1 }.count == ControlID.allCases.count)
    #expect(config.pending.allSatisfy { $0.page != 2 })
    config.clear(pages: 0..<DeckConfig.pageCount)
    #expect(config.pending.count == 45 && config.macSteps.isEmpty)
  }

  /// Building the presets traps on a shortcut that cannot be read.
  @Test func everyPresetFillsAPage() {
    #expect(Set(DeckPreset.all.map(\.name)).count == DeckPreset.all.count)
    for preset in DeckPreset.all { #expect(preset.bindings.count == ControlID.allCases.count) }
    for key in KeyStroke.keys { #expect(KeyStroke("⌃⌥⇧⌘" + key.name) == KeyStroke(modifiers: 15, usage: key.usage)) }
    #expect(SystemShortcut.allCases.allSatisfy { KeyStroke($0.standard) != nil })
  }

  /// An entry as macOS stores it: Mission Control moved to ⌃⇥.
  @Test func aChangedSystemShortcutIsRead() {
    func entry(_ enabled: Bool) -> [String: Any] {
      ["enabled": enabled, "value": ["parameters": [65535, 48, 262_144], "type": "standard"]]
    }
    #expect(SystemShortcut.stroke(from: entry(true)) == KeyStroke("⌃⇥"))
    #expect(SystemShortcut.stroke(from: entry(false)) == nil)
  }

  @Test func swappingMovesAnActionInsteadOfDoublingIt() {
    var config = DeckConfig()
    let copy = KeyBinding(title: "복사", action: .keys([KeyStroke("⌘C")!]))
    config[0, .key1] = copy
    config.swap(0, .key1, .key2)
    #expect(config[0, .key1] == nil && config[0, .key2] == copy)
    config.markStored(.init(page: 0, control: .key2), copy.action)
    config.swap(0, .key2, .key3)
    #expect(config[0, .key2]?.action == .off && config[0, .key3] == copy)
  }

  @Test func undoRestoresChoicesButNotWhatTheKeypadHolds() {
    let deck = DeckController(live: false)
    deck.config.fill(page: 0, with: .basic)
    let slot = DeckConfig.Slot(page: 0, control: .key1)
    deck.config.markStored(slot, deck.config[0, .key1]!.action)
    deck.undoManager.undo()
    #expect(deck.config.isUntouched && deck.config.stored(slot) != nil)
    deck.undoManager.redo()
    #expect(deck.config[0, .key1] == DeckPreset.basic.bindings[.key1])
  }

  @Test func anUnreadableMapIsKept() throws {
    let store = SharedStore(
      directory: FileManager.default.temporaryDirectory.appendingPathComponent("streamdeck-test-\(UUID().uuidString)"))
    defer { try? FileManager.default.removeItem(at: store.directory) }
    #expect(!store.exists(SharedStore.mapFile))
    try store.write(["from": "a newer version"], as: SharedStore.mapFile)
    #expect(store.read(DeckConfig.self, from: SharedStore.mapFile) == nil)
    let kept = try store.setAside(SharedStore.mapFile)
    #expect(!store.exists(SharedStore.mapFile))
    #expect(store.read([String: String].self, from: kept.lastPathComponent) == ["from": "a newer version"])
  }

  @Test func anActionWithNothingToActOnIsNotSaved() {
    var config = DeckConfig()
    let slot = DeckConfig.Slot(page: 0, control: .key1)
    config[0, .key1] = KeyBinding(action: .mac([MacStep(kind: .app)]))
    #expect(config.pending.isEmpty && config.incomplete == [slot])
    config[0, .key1]?.action = .mac([MacStep(kind: .text, value: "안녕")])
    #expect(config.pending == [slot] && config.incomplete.isEmpty)
  }

  @Test func undoTakesTypingAsOneStep() {
    let deck = DeckController(live: false)
    deck.undoManager.groupsByEvent = false
    func step(_ change: () -> Void) {
      deck.undoManager.beginUndoGrouping()
      change()
      deck.undoManager.endUndoGrouping()
    }
    step { deck.config.fill(page: 0, with: .basic) }
    step { deck.config[2, .key9] = KeyBinding(action: .mac([MacStep(kind: .text)])) }
    for text in ["안", "안녕", "안녕하세요"] { step { deck.config[2, .key9]?.action = .mac([MacStep(kind: .text, value: text)]) } }
    for name in ["내", "내 복사"] { step { deck.config[0, .key1]?.title = name } }
    // Letters that register nothing leave empty groups here: undo until something changes.
    func undoOnce() {
      let before = deck.config
      while deck.config == before && deck.undoManager.canUndo { deck.undoManager.undo() }
    }
    undoOnce()
    #expect(deck.config[0, .key1]?.title == "복사")
    #expect(deck.config[2, .key9]?.action == .mac([MacStep(kind: .text, value: "안녕하세요")]))
    undoOnce()
    #expect(deck.config[2, .key9]?.action == .mac([MacStep(kind: .text)]))
    #expect(deck.page == 2 && deck.selected == .key9)
    #expect(deck.config[0, .key1]?.action == DeckPreset.basic.bindings[.key1]?.action)
  }

  @Test func undoBringsBackTheNamesAPresetReplaced() {
    let deck = DeckController(live: false)
    deck.undoManager.groupsByEvent = false
    func step(_ change: () -> Void) {
      deck.undoManager.beginUndoGrouping()
      change()
      deck.undoManager.endUndoGrouping()
    }
    step { deck.config.fill(page: 0, with: .basic) }
    step { deck.config[0, .key1]?.title = "내 복사"; deck.config[0, .key2]?.title = "내 붙여넣기" }
    step { deck.config.fill(page: 0, with: .basic) }
    #expect(deck.config[0, .key1]?.title == "복사")
    deck.undoManager.undo()
    #expect(deck.config[0, .key1]?.title == "내 복사" && deck.config[0, .key2]?.title == "내 붙여넣기")
  }

  @Test func writingAgainKeepsWhatIsKnownAndOldFilesStillRead() throws {
    var config = DeckConfig()
    let slot = DeckConfig.Slot(page: 0, control: .key1)
    config[0, .key1] = KeyBinding(action: .media(.mute))
    config.markStored(slot, .media(.mute))
    let old = try JSONEncoder().encode(config)
    #expect(!String(decoding: old, as: UTF8.self).contains("rewrite"))
    #expect(try JSONDecoder().decode(DeckConfig.self, from: old) == config)
    config.writeAgain(slot)
    #expect(config.pending == [slot] && config.isOverwritten(slot) && config.stored(slot) == .media(.mute))
    #expect(try JSONDecoder().decode(DeckConfig.self, from: JSONEncoder().encode(config)) == config)
    config.markStored(slot, .media(.mute))
    #expect(config.pending.isEmpty)
  }

  @Test func aShortcutIsShownOnlyBehindANameOfItsOwn() {
    let copy = KeypadAction.keys([KeyStroke("⌘C")!])
    #expect(KeyBinding(title: "복사", action: copy).shortcut == "⌘C")
    #expect(KeyBinding(action: copy).shortcut == nil)
    #expect(KeyBinding(title: "소리", action: .media(.mute)).shortcut == nil)
  }

  @Test func theWidgetTurnsOnlyToAnotherPage() throws {
    let store = SharedStore(
      directory: FileManager.default.temporaryDirectory.appendingPathComponent("streamdeck-test-\(UUID().uuidString)"))
    defer { try? FileManager.default.removeItem(at: store.directory) }
    #expect(try !store.turnWidget(to: 0))
    #expect(try store.turnWidget(to: 1))
    #expect(try !store.turnWidget(to: 1))
    #expect(store.read(WidgetPage.self, from: SharedStore.widgetPageFile)?.page == 1)
  }

  @Test func aSaveWritesTheChangesFirstAndThenEveryOtherChoice() {
    var config = DeckConfig()
    let old = DeckConfig.Slot(page: 0, control: .key1), new = DeckConfig.Slot(page: 2, control: .key1)
    config[0, .key1] = KeyBinding(action: .media(.mute))
    config.markStored(old, .media(.mute))
    config[2, .key1] = KeyBinding(action: .media(.volumeUp))
    config[1, .key1] = KeyBinding(action: .mac([MacStep(kind: .app)]))
    #expect(config.pending == [new])
    #expect(config.writable == [new, old])
  }
}
