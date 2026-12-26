import AppKit
import SwiftUI

/// Tells what a key did, on top of whatever is in front, without taking the
/// focus and without the notification permission. An alarm has a panel of its
/// own: what other keys tell must not make it disappear.
final class NoticePanel {
  /// The user closed the alarm.
  var onAlarmClosed: () -> Void = {}

  private var brief: NSPanel?
  private var alarm: NSPanel?
  private var hiding: Timer?
  private var silencing: Timer?
  private var sound: NSSound?

  func show(_ notice: Notice) {
    if notice.staysOpen { showAlarm(notice) } else { showBrief(notice) }
  }

  func closeAlarm() {
    silencing?.invalidate()
    sound?.stop()
    alarm?.close()
    alarm = nil
  }

  private func showBrief(_ notice: Notice) {
    hiding?.invalidate()
    brief?.close()
    brief = panel(notice, below: alarm) {}
    hiding = Timer.scheduledTimer(withTimeInterval: notice.isFailure ? 6 : 2, repeats: false) { [weak self] _ in
      self?.brief?.close()
      self?.brief = nil
    }
  }

  private func showAlarm(_ notice: Notice) {
    closeAlarm()
    alarm = panel(notice, below: nil) { [weak self] in
      self?.closeAlarm()
      self?.onAlarmClosed()
    }
    sound = NSSound(named: "Glass")
    sound?.loops = true
    sound?.play()
    // The panel stays, the sound does not go on forever.
    silencing = Timer.scheduledTimer(withTimeInterval: 8, repeats: false) { [weak self] _ in self?.sound?.stop() }
  }

  private func panel(_ notice: Notice, below other: NSPanel?, close: @escaping () -> Void) -> NSPanel {
    let view = ClickThroughHostingView(rootView: NoticeView(notice: notice, close: close))
    let panel = NSPanel(
      contentRect: NSRect(origin: .zero, size: view.fittingSize), styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    panel.contentView = view
    panel.level = .statusBar
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = true
    panel.hidesOnDeactivate = false
    panel.isReleasedWhenClosed = false
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    if let area = (other?.screen ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame {
      let top = other?.frame.minY ?? area.maxY - 12
      panel.setFrameOrigin(NSPoint(x: area.midX - panel.frame.width / 2, y: top - panel.frame.height - 12))
    }
    panel.orderFrontRegardless()
    return panel
  }
}

/// Another app is in front when a notice shows: its button has to work on the first click.
private final class ClickThroughHostingView: NSHostingView<NoticeView> {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

struct NoticeView: View {
  let notice: Notice
  let close: () -> Void

  var body: some View {
    HStack(spacing: 10) {
      Image(systemName: notice.symbol).font(.title2)
      Text(notice.text).font(.headline).lineLimit(3).frame(maxWidth: 360, alignment: .leading).fixedSize()
      if notice.staysOpen { Button("확인", action: close).buttonStyle(.borderedProminent) }
    }
    .padding(.horizontal, 18).padding(.vertical, 14)
    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.regularMaterial))
    .accessibilityElement(children: .contain)
  }
}
