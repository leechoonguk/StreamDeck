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
    var config = DeckConfig.suggested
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
    config.markStored(slot, config[2, .knob2Right]?.action)
    #expect(config.stored(slot) == .keys([slot.signal]) && config.pending.isEmpty)
    config[2, .knob2Right]?.action = .mac([MacStep(kind: .shortcut, value: "불 끄기"), MacStep(kind: .app)])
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
    config.fillWithSuggestion(page: 0)
    config.clear(pages: 1..<2)
    #expect(!config.isEmpty(page: 0) && config.isEmpty(page: 1))
    #expect(config.pending.filter { $0.page == 1 }.count == ControlID.allCases.count)
    #expect(config.pending.allSatisfy { $0.page != 2 })
    config.clear(pages: 0..<DeckConfig.pageCount)
    #expect(config.pending.count == 45 && config.macSteps.isEmpty)
  }
}
