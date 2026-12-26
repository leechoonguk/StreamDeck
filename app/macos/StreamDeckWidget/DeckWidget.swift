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

/// A cheat sheet of the keypad on the desktop: what each key does, page by
/// page. Small: the nine keys. Medium: knobs beside keys. Large: with names.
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
        VStack(spacing: 8) {
          keyGrid(titles: false, spacing: 6)
          pages(height: 18)
        }
      case .systemMedium:
        HStack(spacing: 16) {
          keyGrid(titles: false, spacing: 8)
          Divider()
          knobs(width: 112)
        }
      default:
        VStack(spacing: 14) {
          header
          HStack(spacing: 14) {
            keyGrid(titles: true, spacing: 8)
            knobs(width: 112)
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
      Text("페이지 \(page + 1)").font(.caption2).foregroundStyle(.secondary)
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

  /// The upper and the lower knob with the pages between them.
  private func knobs(width: CGFloat) -> some View {
    VStack(spacing: 0) {
      knob(0)
      Spacer(minLength: 0)
      pages(height: 22)
      Spacer(minLength: 0)
      knob(1)
    }
    .frame(width: width)
  }

  private func keyGrid(titles: Bool, spacing: CGFloat) -> some View {
    Grid(horizontalSpacing: spacing, verticalSpacing: spacing) {
      ForEach(0..<3, id: \.self) { row in
        GridRow {
          ForEach(ControlID.keys[row * 3..<row * 3 + 3]) { key($0, title: titles) }
        }
      }
    }
  }

  private func key(_ control: ControlID, title: Bool) -> some View {
    let binding = entry.config[page, control]
    return VStack(spacing: 4) {
      icon(binding, font: title ? 22 : 17).frame(width: title ? 32 : 24, height: title ? 32 : 24)
      if title {
        Text(binding?.shownTitle ?? " ").font(.caption2).lineLimit(1).foregroundStyle(.secondary)
      }
    }
    .padding(4)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.fill.secondary))
    .overlay(alignment: .topTrailing) { pendingDot(control).padding(5) }
    .accessibilityElement()
    .accessibilityLabel(describe(control))
  }

  /// Turn left, press, turn right.
  private func knob(_ index: Int) -> some View {
    let controls = ControlID.knobs[index]
    return HStack(spacing: 6) {
      knobPart(controls[0], diameter: 28)
      knobPart(controls[1], diameter: 44)
      knobPart(controls[2], diameter: 28)
    }
  }

  private func knobPart(_ control: ControlID, diameter: CGFloat) -> some View {
    let binding = entry.config[page, control]
    return icon(binding, font: diameter * 0.38)
      .frame(width: diameter * 0.6, height: diameter * 0.6)
      .frame(width: diameter, height: diameter)
      .background(Circle().fill(.fill.secondary))
      .overlay(alignment: .topTrailing) { pendingDot(control) }
      .accessibilityElement()
      .accessibilityLabel(describe(control))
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
      .description("매크로 키패드에 저장한 키 배치를 페이지별로 보여 줍니다.")
      .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
  }
}
