import AppKit
import SwiftUI
import WidgetKit

// Draws the widget (three sizes, light and dark) and the window from their own
// views, over a made-up desk:
//
//   streamdeck-snapshots <output directory>
guard CommandLine.arguments.count == 2 else {
  print("usage: streamdeck-snapshots <output directory>")
  exit(2)
}
let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

var saved = DeckConfig.example
for slot in saved.pending { saved.markStored(slot, saved[slot.page, slot.control]!.action) }
var entry = DeckEntry(date: Date(), config: saved)
for path in ControlID.allCases.compactMap({ DeckConfig.example[0, $0]?.iconPath }) {
  entry.icons[path] = DeckController.iconPNG(path).flatMap(NSImage.init(data:))
}

@MainActor func png(_ view: some View, _ name: String) throws {
  let renderer = ImageRenderer(content: view)
  renderer.scale = 2
  let bitmap = NSBitmapImageRep(cgImage: renderer.cgImage!)
  try bitmap.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(name))
}

@MainActor func tile(_ family: WidgetFamily, _ width: CGFloat, _ height: CGFloat, _ dark: Bool) -> some View {
  DeckWidgetView(entry: entry, family: family)
    .padding(16).frame(width: width, height: height)
    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(dark ? Color(white: 0.17) : .white))
}

try MainActor.assumeIsolated {
  for dark in [true, false] {
    try png(
      HStack(alignment: .top, spacing: 20) {
        VStack(alignment: .leading, spacing: 20) {
          tile(.systemMedium, 364, 170, dark)
          tile(.systemSmall, 170, 170, dark)
        }
        tile(.systemLarge, 364, 382, dark)
      }
      .padding(32).background(dark ? Color(white: 0.08) : Color(white: 0.92))
      .environment(\.colorScheme, dark ? .dark : .light), "widgets-\(dark ? "dark" : "light").png")
  }
  let app = NSApplication.shared
  app.setActivationPolicy(.prohibited)
  app.appearance = NSAppearance(named: .darkAqua)
  let deck = DeckController(live: false)
  deck.config = .example
  deck.selected = .key4
  deck.update = .current
  let window = NSWindow(contentRect: NSRect(origin: .zero, size: DeckView.size), styleMask: [.titled], backing: .buffered, defer: false)
  let host = NSHostingView(rootView: DeckView(deck: deck).background(Color(nsColor: .windowBackgroundColor)))
  window.contentView = host
  host.layoutSubtreeIfNeeded()
  RunLoop.main.run(until: Date().addingTimeInterval(0.5))
  let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
  host.cacheDisplay(in: host.bounds, to: bitmap)
  try bitmap.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent("window.png"))
}
