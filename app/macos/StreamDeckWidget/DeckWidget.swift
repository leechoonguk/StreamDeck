import AppKit
import SwiftUI
import WidgetKit

struct DeckEntry: TimelineEntry {
  let date: Date
  var config: DeckConfig
  var page = 0
  /// App icons by path.
  var icons: [String: NSImage] = [:]
}

struct DeckProvider: TimelineProvider {
  func placeholder(in context: Context) -> DeckEntry { DeckEntry(date: Date(), config: .example) }
  func getSnapshot(in context: Context, completion: @escaping (DeckEntry) -> Void) {
    completion(context.isPreview ? placeholder(in: context) : current())
  }
  func getTimeline(in context: Context, completion: @escaping (Timeline<DeckEntry>) -> Void) {
    completion(Timeline(entries: [current()], policy: .never))
  }

  /// The app reloads the timeline after every change, so one entry is enough.
  private func current() -> DeckEntry {
    let store = SharedStore()
    let page = store?.read(WidgetPage.self, from: SharedStore.widgetPageFile)?.page ?? 0
    let config = store?.read(DeckConfig.self, from: SharedStore.mapFile) ?? DeckConfig()
    var entry = DeckEntry(date: Date(), config: config, page: min(max(page, 0), DeckConfig.pageCount - 1))
    for path in ControlID.allCases.compactMap({ config[entry.page, $0]?.iconPath }) {
      entry.icons[path] = store.flatMap { NSImage(contentsOf: $0.iconFile(for: path)) }
    }
    return entry
  }
}

/// A cheat sheet of the keypad on the desktop: what each control of the page in
/// use does. Small: the nine keys. Medium: knobs beside keys. Large: with the
/// shortcuts behind the names.
struct DeckWidgetView: View {
  @Environment(\.widgetFamily) private var hostFamily
  let entry: DeckEntry
  /// Set when drawn outside a widget host (`make snapshots`).
  var family: WidgetFamily?

  private var page: Int { entry.page }

  var body: some View {
    Group {
      switch family ?? hostFamily {
      case .systemSmall:
        VStack(spacing: 6) {
          keyGrid(large: false, spacing: 5)
          pages(height: 15)
        }
      case .systemMedium:
        HStack(spacing: 12) {
          keyGrid(large: false, spacing: 6)
          VStack(spacing: 0) {
            knob(0, large: false)
            Spacer(minLength: 0)
            pages(height: 16)
            Spacer(minLength: 0)
            knob(1, large: false)
          }
          .frame(width: 112)
        }
      default:
        VStack(spacing: 10) {
          header
          keyGrid(large: true, spacing: 8)
          HStack(spacing: 8) {
            knob(0, large: true)
            knob(1, large: true)
          }
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .containerBackground(.fill.tertiary, for: .widget)
  }

  private var header: some View {
    HStack {
      Label("스트림덱", systemImage: "square.grid.3x3.fill").font(.headline).widgetAccentable()
      Spacer()
      pages(height: 20).frame(width: 120)
    }
  }

  /// 1 2 3: the active page is filled and bold, so it shows without colour too.
  private func pages(height: CGFloat) -> some View {
    HStack(spacing: 6) {
      ForEach(0..<DeckConfig.pageCount, id: \.self) { index in
        Button(intent: PageIntent(index)) {
          Text("\(index + 1)")
            .font(.caption2.weight(index == page ? .bold : .regular))
            .foregroundStyle(index == page ? .primary : .secondary)
            .frame(maxWidth: .infinity).frame(height: height)
            .background(Capsule().fill(.fill.secondary).opacity(index == page ? 1 : 0.35))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("페이지 \(index + 1)")
        .accessibilityAddTraits(index == page ? .isSelected : [])
      }
    }
  }

  private func keyGrid(large: Bool, spacing: CGFloat) -> some View {
    Grid(horizontalSpacing: spacing, verticalSpacing: spacing) {
      ForEach(0..<3, id: \.self) { row in
        GridRow {
          ForEach(ControlID.keys[row * 3..<row * 3 + 3]) { key($0, large: large) }
        }
      }
    }
  }

  private func key(_ control: ControlID, large: Bool) -> some View {
    let binding = entry.config[page, control]
    return VStack(spacing: large ? 3 : 1) {
      icon(binding, font: large ? 20 : 14).frame(width: large ? 28 : 18, height: large ? 28 : 18)
      Text(binding?.shownTitle ?? " ")
        .font(.system(size: large ? 11 : 9, weight: .medium)).lineLimit(1).minimumScaleFactor(0.85)
      if large, let shortcut = binding?.shortcut {
        Text(shortcut).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
      }
    }
    .padding(.horizontal, 2)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(RoundedRectangle(cornerRadius: large ? 10 : 8, style: .continuous).fill(.fill.secondary))
    .overlay(alignment: .topTrailing) { pendingDot(control).padding(large ? 5 : 3) }
    .accessibilityElement()
    .accessibilityLabel(describe(control))
  }

  /// Turn left, press, turn right: a line each, as a name does not fit on a knob.
  private func knob(_ index: Int, large: Bool) -> some View {
    VStack(spacing: large ? 5 : 2) {
      ForEach(Array(zip(ControlID.knobs[index], ["arrow.counterclockwise", "circle.fill", "arrow.clockwise"])), id: \.0) { control, turn in
        let binding = entry.config[page, control]
        HStack(spacing: 5) {
          Image(systemName: turn).font(.system(size: turn == "circle.fill" ? 5 : 8, weight: .semibold))
            .foregroundStyle(.secondary).frame(width: 10)
          icon(binding, font: large ? 12 : 10).frame(width: 16, height: large ? 16 : 14)
          Text(binding?.shownTitle ?? " ").font(.system(size: large ? 11 : 10, weight: .medium)).lineLimit(1)
          Spacer(minLength: 0)
          if large, let shortcut = binding?.shortcut {
            Text(shortcut).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
          }
          pendingDot(control)
        }
        .accessibilityElement()
        .accessibilityLabel(describe(control))
      }
    }
    .padding(.horizontal, 6).padding(.vertical, large ? 7 : 4)
    .background(RoundedRectangle(cornerRadius: large ? 10 : 8, style: .continuous).fill(.fill.secondary))
  }

  @ViewBuilder private func icon(_ binding: KeyBinding?, font: CGFloat) -> some View {
    if let path = binding?.iconPath, let image = entry.icons[path] {
      if #available(macOS 15, *) {
        Image(nsImage: image).resizable().widgetAccentedRenderingMode(.fullColor)
      } else {
        Image(nsImage: image).resizable()
      }
    } else {
      Image(systemName: binding?.shownSymbol ?? "circle.dashed")
        .font(.system(size: font, weight: .medium))
        .opacity(binding == nil ? 0.25 : 1)
        .widgetAccentable()
    }
  }

  /// Chosen in the app, not on the keypad yet: the key still does something else.
  @ViewBuilder private func pendingDot(_ control: ControlID) -> some View {
    if entry.config.isUnsaved(page, control) { Circle().fill(.orange).frame(width: 5, height: 5) }
  }

  private func describe(_ control: ControlID) -> String {
    "\(control.label), \(entry.config[page, control]?.shownTitle ?? "정하지 않음")" + (entry.config.isUnsaved(page, control) ? ", 저장 안 됨" : "")
  }
}

struct DeckWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "DeckWidget", provider: DeckProvider()) { DeckWidgetView(entry: $0) }
      .configurationDisplayName("스트림덱")
      .description("지금 쓰는 페이지의 키와 노브가 하는 일을 보여 줍니다.")
      .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
  }
}
