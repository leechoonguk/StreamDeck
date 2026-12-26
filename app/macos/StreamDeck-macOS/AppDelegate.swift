import AppKit
import SwiftUI

@main
struct DeckApp: App {
  @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

  /// The window is AppKit's, as in Juice, so the menu can always reopen it.
  var body: some Scene {
    Settings { EmptyView() }.commands { CommandGroup(replacing: .appSettings) {} }
  }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
  private let deck = DeckController()
  private let updater = Updater()
  private let notices = NoticePanel()
  private var statusItem: NSStatusItem?

  private lazy var window: NSWindow = {
    let window = DeckWindow(
      contentRect: NSRect(origin: .zero, size: DeckView.size),
      styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
    window.title = "스트림덱"
    window.isReleasedWhenClosed = false
    window.contentViewController = NSHostingController(rootView: DeckView(deck: deck))
    window.setContentSize(DeckView.size)
    if !window.setFrameUsingName("main") { window.center() }
    window.setFrameAutosaveName("main")
    window.delegate = self
    return window
  }()

  func applicationDidFinishLaunching(_ notification: Notification) {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    item.button?.image = NSImage(systemSymbolName: "square.grid.3x3.fill", accessibilityDescription: "스트림덱")
    let menu = NSMenu()
    menu.delegate = self
    item.menu = menu
    statusItem = item
    item.button?.imagePosition = .imageLeading
    item.button?.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
    deck.onNotice = { [notices] in notices.show($0) }
    deck.closeAlarm = { [notices] in notices.closeAlarm() }
    notices.onAlarmClosed = { [deck] in deck.alarmClosed() }
    deck.onCountdown = { [weak item] in item?.button?.title = $0.map { " " + $0 } ?? "" }
    updater.onStatus = { [deck] in deck.update = $0 }
    deck.checkForUpdates = { [updater] in updater.check() }
    deck.resumeTimer()
    updater.start()
    showWindow()
  }

  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    menu.addItem(withTitle: deck.connected ? "키패드가 USB로 연결됨" : "키패드 USB 연결 안 됨", action: nil, keyEquivalent: "")
    menu.addItem(.separator())
    if let left = deck.countdown.remaining(at: Date()) {
      menu.addItem(withTitle: "타이머 취소 (\(left) 남음)", action: #selector(stopTimer), keyEquivalent: "").target = self
    }
    menu.addItem(withTitle: "스트림덱 열기…", action: #selector(showWindow), keyEquivalent: "").target = self
    let login = menu.addItem(withTitle: "로그인 시 열기", action: #selector(toggleLogin), keyEquivalent: "")
    login.target = self
    login.state = LoginItem.isOn ? .on : .off
    menu.addItem(.separator())
    menu.addItem(withTitle: "스트림덱 \(UpdateStatus.version)" + (deck.update.text.isEmpty ? "" : " · \(deck.update.text)"), action: nil, keyEquivalent: "")
    menu.addItem(withTitle: deck.update.buttonTitle, action: #selector(checkForUpdates), keyEquivalent: "").target = self
    menu.addItem(.separator())
    menu.addItem(withTitle: "종료", action: #selector(NSApplication.terminate), keyEquivalent: "q")
  }

  @objc private func toggleLogin() { deck.setOpensAtLogin(!LoginItem.isOn) }

  @objc private func stopTimer() { deck.stopTimer() }

  @objc private func checkForUpdates() { updater.check() }

  func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? { deck.undoManager }

  @objc private func showWindow() {
    NSApp.activate()
    window.makeKeyAndOrderFront(nil)
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
    showWindow()
    return false
  }
}
