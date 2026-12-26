import AppKit
import Carbon.HIToolbox

/// Carries out what the keypad cannot do alone. The keypad sends a shortcut kept
/// for one control; macOS tells this app when exactly that shortcut is pressed.
/// No other key reaches the app, so this needs no permission.
final class MacRunner {
  private static let signature: OSType = 0x4445_434B  // "DECK"

  private let onPress: (DeckConfig.Slot) -> Void
  private var hotKeys: [DeckConfig.Slot: EventHotKeyRef] = [:]
  private var handler: EventHandlerRef?

  init(onPress: @escaping (DeckConfig.Slot) -> Void) {
    self.onPress = onPress
    var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, context in
        var id = EventHotKeyID()
        let status = GetEventParameter(
          event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
          MemoryLayout<EventHotKeyID>.size, nil, &id)
        guard status == noErr, let context, id.signature == MacRunner.signature,
          DeckConfig.Slot.all.indices.contains(Int(id.id))
        else { return OSStatus(eventNotHandledErr) }
        Unmanaged<MacRunner>.fromOpaque(context).takeUnretainedValue().onPress(DeckConfig.Slot.all[Int(id.id)])
        return noErr
      }, 1, &pressed, Unmanaged.passUnretained(self).toOpaque(), &handler)
  }

  deinit {
    hotKeys.values.forEach { UnregisterEventHotKey($0) }
    if let handler { RemoveEventHandler(handler) }
  }

  /// Registers the shortcuts of exactly these controls. Returns those macOS refused.
  func listen(for slots: Set<DeckConfig.Slot>) -> [DeckConfig.Slot] {
    for (slot, hotKey) in hotKeys where !slots.contains(slot) {
      UnregisterEventHotKey(hotKey)
      hotKeys[slot] = nil
    }
    var refused: [DeckConfig.Slot] = []
    for (index, slot) in DeckConfig.Slot.all.enumerated() where slots.contains(slot) && hotKeys[slot] == nil {
      let masks = [(KeyStroke.control, controlKey), (KeyStroke.shift, shiftKey), (KeyStroke.option, optionKey), (KeyStroke.command, cmdKey)]
      let modifiers = masks.reduce(0) { slot.signal.modifiers & $1.0 != 0 ? $0 | $1.1 : $0 }
      var hotKey: EventHotKeyRef?
      let status = RegisterEventHotKey(
        UInt32(slot.signalMacCode), UInt32(modifiers), EventHotKeyID(signature: Self.signature, id: UInt32(index)),
        GetApplicationEventTarget(), 0, &hotKey)
      if status == noErr, let hotKey { hotKeys[slot] = hotKey } else { refused.append(slot) }
    }
    return refused
  }

  // MARK: Running

  /// Starts the steps in order; `report` gets a sentence for each that failed, on the main thread.
  static func run(_ steps: [MacStep], report: @escaping (String) -> Void) {
    func fail(_ text: String) { DispatchQueue.main.async { report(text) } }
    for step in steps {
      switch step.kind {
      case .app:
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: step.value), configuration: .init()) { _, error in
          if let error { fail("\(step.title) 실패: \(error.localizedDescription)") }
        }
      case .quit:
        guard let id = Bundle(path: step.value)?.bundleIdentifier else { fail("\(step.title) 실패: 앱을 찾을 수 없습니다."); continue }
        NSRunningApplication.runningApplications(withBundleIdentifier: id).forEach { $0.terminate() }
      case .file:
        if !NSWorkspace.shared.open(URL(fileURLWithPath: step.value)) { fail("\(step.title)을(를) 열지 못했습니다.") }
      case .url:
        guard let url = step.url, NSWorkspace.shared.open(url) else { fail("주소를 열지 못했습니다: \(step.value)"); continue }
      case .shortcut:
        let process = shortcuts(["run", step.value])
        process.terminationHandler = { if $0.terminationStatus != 0 { fail("단축어 \(step.value)을(를) 실행하지 못했습니다.") } }
        do { try process.run() } catch { fail("단축어를 실행하지 못했습니다: \(error.localizedDescription)") }
      }
    }
  }

  /// The names in the Shortcuts app. Blocks; call it off the main thread.
  static func shortcutNames() -> [String] {
    let process = shortcuts(["list"]), output = Pipe()
    process.standardOutput = output
    guard (try? process.run()) != nil else { return [] }
    let data = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init).sorted()
  }

  private static func shortcuts(_ arguments: [String]) -> Process {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
    process.arguments = arguments
    process.standardError = FileHandle.nullDevice
    return process
  }
}
