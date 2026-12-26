import AppKit
import Combine
import Foundation
import OSLog
import WidgetKit

/// The app's state: the key map, and whether it can be stored on the keypad now.
final class DeckController: ObservableObject {
  @Published var config: DeckConfig {
    didSet {
      guard config != oldValue else { return }
      if config.differs(from: oldValue) {
        undoManager.registerUndo(withTarget: self) { $0.config.restoreChoices(of: oldValue) }
      }
      publish()
    }
  }
  @Published var selected: ControlID = .key1
  @Published var page = 0
  @Published private(set) var connected = false
  @Published private(set) var saving = false
  @Published var message: String?
  @Published var asksAboutLogin = false
  @Published var update = UpdateStatus.unknown
  /// Set by the app delegate, which owns the updater.
  var checkForUpdates: () -> Void = {}

  /// The window's own, so ⌘Z and the button undo the same steps.
  let undoManager = UndoManager()

  /// Read with `make app-logs`: whether a press reached the app, and what was stored.
  private static let log = Logger(subsystem: "com.uk.deck", category: "keypad")

  private let store: SharedStore?
  private var connectionTimer: Timer?
  private var runner: MacRunner?

  /// `live: false` draws the window without touching the keypad or any file.
  init(live: Bool = true) {
    store = live ? SharedStore() : nil
    config = store?.read(DeckConfig.self, from: SharedStore.mapFile) ?? DeckConfig()
    guard live else {
      connected = true
      return
    }
    if store == nil { message = "공유 폴더를 열 수 없어 키 배치를 기억하지 못합니다." }
    runner = MacRunner { [weak self] slot in
      Self.log.notice("signal: page \(slot.page + 1) \(slot.control.rawValue, privacy: .public)")
      guard let self, let steps = self.config.macSteps[slot] else { return }
      self.test(steps)
    }
    listen()
    let macControls = config.macSteps.keys.map { "\($0.page + 1)-\($0.control.rawValue)" }.sorted().joined(separator: " ")
    Self.log.notice("start: \(self.config.pending.count) not stored, Mac acts for [\(macControls, privacy: .public)]")
    connected = KeypadUSB.isConnected
    connectionTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
      let now = KeypadUSB.isConnected
      if let self, now != self.connected { self.connected = now }
    }
  }

  /// Controls the next save overwrites for the first time: what they hold now is lost.
  var firstOverwrites: Int { config.pending.filter { config.stored($0) == nil }.count }

  /// Stores every changed control on the keypad. Each one counts as stored as
  /// soon as it is, so a pulled cable leaves only the rest to save.
  func save() {
    let jobs = config.pending.compactMap { slot in config[slot.page, slot.control].map { (slot, $0.action) } }
    guard !saving, !jobs.isEmpty else { return }
    saving = true
    message = nil
    DispatchQueue.global(qos: .userInitiated).async {
      var stored: [(DeckConfig.Slot, KeypadAction)] = []
      var failure: Error?
      do {
        let keypad = try KeypadUSB()
        defer { keypad.close() }
        for (slot, action) in jobs {
          for report in KeypadPackets.reports(for: action, control: slot.control, page: slot.page) { try keypad.write(report) }
          stored.append((slot, action))
        }
      } catch { failure = error }
      DispatchQueue.main.async { [stored, failure] in
        var config = self.config
        for (slot, action) in stored { config.markStored(slot, action) }
        self.config = config
        self.saving = false
        Self.log.notice("stored \(stored.count) of \(jobs.count): \(failure?.localizedDescription ?? "ok", privacy: .public)")
        self.message = failure.map { "\(stored.count)개를 저장한 뒤 멈췄습니다. \($0.localizedDescription)" }
          ?? "\(stored.count)개를 키패드에 저장했습니다. 이제 블루투스로도 동작합니다."
        if failure == nil, !config.macSteps.isEmpty, LoginItem.shouldAsk() { self.asksAboutLogin = true }
      }
    }
  }

  func swap(_ first: ControlID, _ second: ControlID) {
    config.swap(page, first, second)
    selected = second
  }

  func setOpensAtLogin(_ on: Bool) {
    objectWillChange.send()
    do { try LoginItem.set(on) }
    catch { message = "로그인 항목을 바꾸지 못했습니다: \(error.localizedDescription)" }
  }

  /// Runs what a control does, to try it without the keypad.
  func test(_ steps: [MacStep]) {
    MacRunner.run(steps) {
      Self.log.error("step failed: \($0)")
      self.message = $0
    }
  }

  private func listen() {
    let refused = runner?.listen(for: Set(config.macSteps.keys)) ?? []
    if !refused.isEmpty {
      Self.log.error("macOS refused \(refused.count) shortcuts")
      message = "다른 앱이 같은 신호를 쓰고 있어 동작하지 않는 자리: " + refused.map { "페이지 \($0.page + 1) \($0.control.label)" }.joined(separator: ", ")
    }
  }

  /// The widget cannot read other apps, so their icons are drawn here.
  private func writeIcons(to store: SharedStore) throws {
    for path in Set(DeckConfig.Slot.all.compactMap { config[$0.page, $0.control]?.iconPath }) {
      let file = store.iconFile(for: path)
      guard !FileManager.default.fileExists(atPath: file.path) else { continue }
      try Self.iconPNG(path)?.write(to: file, options: .atomic)
    }
  }

  static func iconPNG(_ path: String) -> Data? {
    let side = 128
    guard let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
    else { return nil }
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSWorkspace.shared.icon(forFile: path).draw(in: NSRect(x: 0, y: 0, width: side, height: side))
    return bitmap.representation(using: .png, properties: [:])
  }

  private func publish() {
    guard let store else { return }
    listen()
    do {
      try store.write(config, as: SharedStore.mapFile)
      try writeIcons(to: store)
    } catch { message = "키 배치를 기억하지 못했습니다: \(error.localizedDescription)" }
    WidgetCenter.shared.reloadAllTimelines()
  }
}
