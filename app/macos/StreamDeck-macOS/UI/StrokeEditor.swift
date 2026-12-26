import AppKit
import SwiftUI

/// One key with modifiers: chosen from the menu, or recorded by pressing it.
/// The menu is for what cannot be recorded: macOS takes its own shortcuts,
/// such as the screen capture ones, before any window sees them.
struct StrokeEditor: View {
  let stroke: KeyStroke
  let onChange: (KeyStroke) -> Void
  @State private var monitor: Any?

  var body: some View {
    HStack(spacing: 4) {
      ForEach(KeyStroke.marks, id: \.bit) { bit, mark in
        Toggle(mark, isOn: Binding(
          get: { stroke.modifiers & bit != 0 },
          set: { onChange(KeyStroke(modifiers: $0 ? stroke.modifiers | bit : stroke.modifiers & ~bit, usage: stroke.usage)) }))
          .toggleStyle(.button)
      }
      Picker("키", selection: Binding(get: { stroke.usage }, set: { onChange(KeyStroke(modifiers: stroke.modifiers, usage: $0)) })) {
        ForEach(KeyStroke.keys, id: \.usage) { Text($0.name).tag($0.usage) }
      }
      .labelsHidden().fixedSize()
      Button(monitor == nil ? "녹화" : "누르세요…") { monitor == nil ? start() : stop() }
    }
    .onDisappear(perform: stop)
  }

  private func start() {
    monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
      if let key = KeyStroke.keys.first(where: { $0.macCode == event.keyCode }) {
        let flags: [(NSEvent.ModifierFlags, UInt8)] = [
          (.control, KeyStroke.control), (.option, KeyStroke.option), (.shift, KeyStroke.shift), (.command, KeyStroke.command),
        ]
        let modifiers = flags.reduce(UInt8(0)) { event.modifierFlags.contains($1.0) ? $0 | $1.1 : $0 }
        onChange(KeyStroke(modifiers: modifiers, usage: key.usage))
      }
      stop()
      return nil
    }
  }

  private func stop() {
    if let monitor { NSEvent.removeMonitor(monitor) }
    monitor = nil
  }
}
