import AppKit
import ServiceManagement
import SwiftUI

@main
struct DeckApp: App {
  @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

  /// The window is AppKit's, as in Juice, so the menu can always reopen it.
  var body: some Scene {
    Settings { EmptyView() }.commands { CommandGroup(replacing: .appSettings) {} }
  }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
  private let deck = DeckController()
  private var statusItem: NSStatusItem?

  private lazy var window: NSWindow = {
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 780, height: 520),
      styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
    window.title = "스트림덱"
    window.isReleasedWhenClosed = false
    window.contentViewController = NSHostingController(rootView: DeckView(deck: deck))
    window.setContentSize(NSSize(width: 780, height: 520))
    if !window.setFrameUsingName("main") { window.center() }
    window.setFrameAutosaveName("main")
    return window
  }()

  func applicationDidFinishLaunching(_ notification: Notification) {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item.button?.image = NSImage(systemSymbolName: "square.grid.3x3.fill", accessibilityDescription: "스트림덱")
    let menu = NSMenu()
    menu.delegate = self
    item.menu = menu
    statusItem = item
    showWindow()
  }

  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    menu.addItem(withTitle: deck.connected ? "키패드가 USB로 연결됨" : "키패드 USB 연결 안 됨", action: nil, keyEquivalent: "")
    menu.addItem(.separator())
    menu.addItem(withTitle: "스트림덱 열기…", action: #selector(showWindow), keyEquivalent: "").target = self
    let login = menu.addItem(withTitle: "로그인 시 열기", action: #selector(toggleLogin), keyEquivalent: "")
    login.target = self
    login.state = SMAppService.mainApp.status == .enabled ? .on : .off
    menu.addItem(.separator())
    menu.addItem(withTitle: "종료", action: #selector(NSApplication.terminate), keyEquivalent: "q")
  }

  @objc private func toggleLogin() {
    do {
      if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
      else { try SMAppService.mainApp.register() }
    } catch { deck.message = "로그인 항목을 바꾸지 못했습니다: \(error.localizedDescription)" }
  }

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
