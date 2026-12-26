import SwiftUI

/// Chooses an icon by looking at it; empty means the action's own.
struct SymbolPicker: View {
  let shown: String
  @Binding var symbol: String
  @State private var open = false

  private static let symbols = [
    "doc.on.doc", "clipboard", "scissors", "arrow.uturn.backward", "arrow.uturn.forward", "trash", "square.and.arrow.down", "square.and.arrow.up",
    "camera.viewfinder", "camera.fill", "photo", "magnifyingglass", "plus.magnifyingglass", "minus.magnifyingglass", "lock.fill", "power",
    "macwindow.on.rectangle", "macwindow", "sidebar.left", "square.grid.2x2.fill", "plus.square", "xmark.square", "minus.square", "eye.slash",
    "chevron.left", "chevron.right", "arrow.up", "arrow.down", "arrow.clockwise", "house.fill", "star.fill", "heart.fill",
    "mic.fill", "mic.slash.fill", "video.fill", "hand.raised.fill", "phone.fill", "phone.down.fill", "bubble.left.fill", "envelope.fill",
    "person.fill", "person.2.fill", "calendar", "clock.fill", "timer", "bell.fill", "checkmark.circle.fill", "note.text",
    "play.fill", "pause.fill", "stop.fill", "backward.fill", "forward.fill", "gobackward", "goforward", "record.circle",
    "music.note", "headphones", "speaker.wave.3.fill", "speaker.slash.fill", "sun.max.fill", "moon.fill", "lightbulb.fill", "bolt.fill",
    "terminal", "chevron.left.forwardslash.chevron.right", "command", "globe", "folder.fill", "doc.text", "gearshape", "wand.and.stars",
    "gamecontroller.fill", "cup.and.saucer.fill", "cart.fill", "map.fill", "bookmark.fill", "tag.fill", "paintbrush.fill", "face.smiling",
  ]

  var body: some View {
    LabeledContent("아이콘") {
      Button { open = true } label: { Image(systemName: shown).frame(width: 24, height: 18) }
        .accessibilityLabel("아이콘 고르기")
        .popover(isPresented: $open) {
          VStack(spacing: 12) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(32), spacing: 4), count: 8), spacing: 4) {
              ForEach(Self.symbols, id: \.self) { name in
                Button { choose(name) } label: {
                  Image(systemName: name)
                    .frame(width: 32, height: 30)
                    .background(RoundedRectangle(cornerRadius: 6).fill(name == symbol ? Color.accentColor.opacity(0.35) : .clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
              }
            }
            Button("기본 아이콘으로") { choose("") }.disabled(symbol.isEmpty)
          }
          .padding(14)
        }
    }
  }

  private func choose(_ name: String) {
    symbol = name
    open = false
  }
}
