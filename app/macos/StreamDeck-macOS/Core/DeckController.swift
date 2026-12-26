import AppKit
import Combine
import Foundation
import OSLog
import WidgetKit

/// What the Mac tells after a key was pressed.
struct Notice: Equatable {
  let symbol: String
  let text: String
  /// Waits for a click, with a sound: a timer that is over.
  var staysOpen = false
  var isFailure = false

  static func failure(_ text: String) -> Notice {
    Notice(symbol: "exclamationmark.triangle.fill", text: text, isFailure: true)
  }
}

/// The app's state: the key map, and whether it can be stored on the keypad now.
final class DeckController: ObservableObject {
  @Published var config: DeckConfig {
    didSet {
      guard config != oldValue else { return }
      registerUndo(of: oldValue)
      publish()
    }
  }
  @Published var selected: ControlID = .key1 { didSet { if selected != oldValue { typing = nil } } }
  @Published var page = 0 { didSet { if page != oldValue { typing = nil } } }
  @Published private(set) var connected = false
  @Published private(set) var saving = false
  @Published var message: String?
  @Published var asksAboutLogin = false
  @Published var update = UpdateStatus.unknown
  @Published private(set) var countdown = Countdown()

  /// Set by the app delegate, which owns the panel, the menu bar item and the updater.
  var onNotice: (Notice) -> Void = { _ in }
  var onCountdown: (String?) -> Void = { _ in }
  var closeAlarm: () -> Void = {}
  var checkForUpdates: () -> Void = {}

  /// The window's own, so ⌘Z and the button undo the same steps.
  let undoManager = UndoManager()

  /// Read with `make app-logs`: whether a press reached the app, and what was stored.
  private static let log = Logger(subsystem: "com.uk.deck", category: "keypad")

  /// Where an unreadable key map was put.
  @Published private(set) var keptFile: URL?

  private struct Typing: Equatable {
    let slot: DeckConfig.Slot
    let isName: Bool
  }

  private let store: SharedStore?
  private let live: Bool
  /// The text being typed now: its letters are one step to undo.
  private var typing: Typing?
  private var alarmMinutes: Int?
  private var widgetReload: Timer?
  private var connectionTimer: Timer?
  private var runner: MacRunner?
  private var ticking: Timer?
  /// Keeps macOS from slowing the app down while a timer runs in the background.
  private var activity: NSObjectProtocol?

  /// `live: false` draws the window without touching the keypad or any file.
  init(live: Bool = true) {
    self.live = live
    var store = live ? SharedStore() : nil
    let saved = store?.read(DeckConfig.self, from: SharedStore.mapFile)
    if saved == nil, let opened = store, opened.exists(SharedStore.mapFile) {
      do {
        keptFile = try opened.setAside(SharedStore.mapFile)
        message = "키 배치 파일을 읽지 못해 새로 시작합니다. 앱을 여는 키도 다시 정해야 합니다. 원래 파일은 보관했습니다."
      } catch {
        // Writing would destroy the only copy.
        store = nil
        message = "키 배치 파일을 읽지 못했습니다. 원래 파일을 지키려고 지금 바꾸는 내용은 저장하지 않습니다."
      }
    }
    self.store = store
    config = saved ?? DeckConfig()
    guard live else {
      connected = true
      return
    }
    if store == nil && message == nil { message = "공유 폴더를 열 수 없어 키 배치를 기억하지 못합니다." }
    runner = MacRunner { [weak self] slot in
      Self.log.notice("signal: page \(slot.page + 1) \(slot.control.rawValue, privacy: .public)")
      guard let self else { return }
      self.turnWidget(to: slot.page)
      guard let steps = self.config.macSteps[slot] else { return }
      self.perform(steps)
    }
    listen()
    // The widget may lack an icon, or still show what an earlier version drew.
    if let store {
      do { try writeIcons(to: store) } catch { Self.log.error("icons not written: \(error.localizedDescription, privacy: .public)") }
      WidgetCenter.shared.reloadAllTimelines()
    }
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

  /// Stores every chosen control on the keypad, the changed ones first. Each one counts as stored as
  /// soon as it is, so a pulled cable leaves only the rest to save.
  func save() {
    let jobs = config.writable.compactMap { slot in config[slot.page, slot.control].map { (slot, $0.action) } }
    guard !saving, !jobs.isEmpty else { return }
    saving = true
    typing = nil
    closeMessage()
    DispatchQueue.global(qos: .userInitiated).async {
      var stored: [(DeckConfig.Slot, KeypadAction)] = []
      var failure: Error?
      var writing: DeckConfig.Slot?
      do {
        let keypad = try KeypadUSB()
        defer { keypad.close() }
        for (slot, action) in jobs {
          writing = slot
          for report in KeypadPackets.reports(for: action, control: slot.control, page: slot.page) { try keypad.write(report) }
          writing = nil
          stored.append((slot, action))
        }
      } catch { failure = error }
      DispatchQueue.main.async { [stored, failure, broken = writing] in
        var config = self.config
        // The control being written when it failed may hold anything now.
        if let broken { config.writeAgain(broken) }
        for (slot, action) in stored { config.markStored(slot, action) }
        self.config = config
        self.saving = false
        Self.log.notice("stored \(stored.count) of \(jobs.count): \(failure?.localizedDescription ?? "ok", privacy: .public)")
        // `config` was just written and may have left a problem in `message`.
        let result = failure.map { "\(stored.count)개를 저장한 뒤 멈췄습니다. \($0.localizedDescription)" }
          ?? "\(stored.count)개를 키패드에 저장했습니다. 이제 블루투스로도 동작합니다."
        let forgotten = self.live && self.store == nil ? "키 배치 파일에는 기억하지 못했습니다." : nil
        self.message = [result, self.message, forgotten].compactMap { $0 }.joined(separator: " ")
        if failure == nil, !config.macSteps.isEmpty, LoginItem.shouldAsk() { self.asksAboutLogin = true }
      }
    }
  }

  func closeMessage() {
    message = nil
    keptFile = nil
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

  /// Carries out what a control does, in order.
  func perform(_ steps: [MacStep]) {
    if steps.allSatisfy(\.isEmpty) { return onNotice(.failure("이 키에 할 일을 아직 정하지 않았습니다")) }
    for step in steps where !step.isEmpty {
      switch step.kind {
      case .timer: step.minutes.map(toggleTimer)
      case .text: copy(step)
      default:
        MacRunner.run(step) {
          Self.log.error("step failed: \($0)")
          self.onNotice(.failure($0))
        }
      }
    }
  }

  func stopTimer() {
    countdown.stop()
    saveCountdown()
    ticking?.invalidate()
    activity.map(ProcessInfo.processInfo.endActivity)
    activity = nil
    onCountdown(nil)
  }

  /// Goes on with a timer that ran when the app was closed.
  func resumeTimer() {
    guard live, let data = UserDefaults.standard.data(forKey: Self.countdownKey),
      let saved = try? JSONDecoder().decode(Countdown.self, from: data), saved.isRunning,
      // Yesterday's timer is no news.
      !saved.isOver(at: Date().addingTimeInterval(-3600))
    else { return }
    countdown = saved
    startTicking()
  }

  /// The alarm was closed: its key starts a new timer again.
  func alarmClosed() { alarmMinutes = nil }

  private func copy(_ step: MacStep) {
    NSPasteboard.general.clearContents()
    let copied = NSPasteboard.general.setString(step.value, forType: .string)
    onNotice(copied ? Notice(symbol: "doc.on.clipboard", text: "복사했습니다: \(step.name)") : .failure("문구를 복사하지 못했습니다."))
  }

  private func toggleTimer(_ minutes: Int) {
    if let ringing = alarmMinutes {
      closeAlarm()
      alarmMinutes = nil
      if ringing == minutes { return }
    }
    guard countdown.toggle(minutes: minutes, now: Date()) else {
      stopTimer()
      return onNotice(Notice(symbol: "timer", text: "타이머를 취소했습니다"))
    }
    onNotice(Notice(symbol: "timer", text: "\(minutes)분 타이머를 시작했습니다"))
    saveCountdown()
    startTicking()
  }

  private func startTicking() {
    ticking?.invalidate()
    // Keeps the Mac from falling asleep before the timer is over; the display may.
    activity = activity ?? ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "timer")
    let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.tick() }
    RunLoop.main.add(timer, forMode: .common)  // also while a menu is open
    ticking = timer
    tick()
  }

  private func tick() {
    let now = Date()
    guard countdown.isOver(at: now) else { return onCountdown(countdown.remaining(at: now)) }
    let text = countdown.overText(at: now)
    alarmMinutes = countdown.minutes
    stopTimer()
    onNotice(Notice(symbol: "timer", text: text, staysOpen: true))
  }

  private static let countdownKey = "countdown"

  private func saveCountdown() {
    guard live else { return }
    UserDefaults.standard.set(try? JSONEncoder().encode(countdown), forKey: Self.countdownKey)
  }

  private func registerUndo(of earlier: DeckConfig) {
    let changed = config.changedSlots(from: earlier)
    guard let first = changed.first else { return }
    let typed = changed.count == 1 ? typing(in: first, since: earlier) : nil
    defer { typing = typed }
    if typed != nil && typed == typing && !undoManager.isUndoing && !undoManager.isRedoing { return }
    undoManager.registerUndo(withTarget: self) {
      $0.config.restore(changed, from: earlier)
      // Show what came back, which may be on another page.
      ($0.page, $0.selected) = (first.page, first.control)
      $0.typing = nil
    }
  }

  /// The text that changed when nothing else did: a name, a phrase or an address.
  private func typing(in slot: DeckConfig.Slot, since earlier: DeckConfig) -> Typing? {
    guard let old = earlier[slot.page, slot.control], let new = config[slot.page, slot.control], old.symbol == new.symbol
    else { return nil }
    if old.action == new.action { return Typing(slot: slot, isName: true) }
    guard old.title == new.title, case .mac(let before) = old.action, case .mac(let after) = new.action,
      before.map(\.kind) == after.map(\.kind),
      zip(before, after).allSatisfy({ $0 == $1 || $0.kind == .text || $0.kind == .url })
    else { return nil }
    return Typing(slot: slot, isName: false)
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

  /// The keypad does not tell its page. A signal does, as each page has its own.
  private func turnWidget(to page: Int) {
    do {
      if try store?.turnWidget(to: page) == true { WidgetCenter.shared.reloadAllTimelines() }
    } catch { Self.log.error("widget page not written: \(error.localizedDescription, privacy: .public)") }
  }

  private func publish() {
    listen()
    guard let store else { return }
    do {
      try store.write(config, as: SharedStore.mapFile)
      try writeIcons(to: store)
    } catch { message = "키 배치를 기억하지 못했습니다: \(error.localizedDescription)" }
    // Typing changes the map with every letter.
    widgetReload?.invalidate()
    widgetReload = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { _ in WidgetCenter.shared.reloadAllTimelines() }
  }
}
