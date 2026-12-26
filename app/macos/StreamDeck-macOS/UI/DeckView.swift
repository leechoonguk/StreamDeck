import AppKit
import SwiftUI

/// The keypad on the left, what the selected control sends on the right.
struct DeckView: View {
  @ObservedObject var deck: DeckController
  @State private var confirming = false
  @State private var replacement: Replacement?

  /// A change that replaces whole pages of the map.
  private enum Replacement {
    case suggestion, clearPage, clearAll
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 0) {
        pad.frame(width: 330)
        Divider()
        ControlEditor(deck: deck, control: deck.selected).id("\(deck.page)-\(deck.selected.rawValue)")
      }
      if let message = deck.message {
        Divider()
        HStack {
          Text(message).font(.callout)
          Spacer()
          Button("닫기") { deck.message = nil }
        }
        .padding(10)
      }
    }
    .frame(minWidth: 720, minHeight: 470)
  }

  private var pad: some View {
    VStack(spacing: 18) {
      HStack(spacing: 6) {
        Circle().fill(deck.connected ? .green : .secondary).frame(width: 7, height: 7)
        Text(deck.connected ? "USB 연결됨" : "USB 연결 안 됨").font(.callout).foregroundStyle(.secondary)
        Spacer()
        Picker("페이지", selection: $deck.page) {
          ForEach(0..<DeckConfig.pageCount, id: \.self) { Text("\($0 + 1)").tag($0) }
        }
        .pickerStyle(.segmented).labelsHidden().fixedSize()
        Menu("배치", systemImage: "ellipsis.circle") {
          Button("추천 배치로 채우기…") { replacement = .suggestion }
          Divider()
          Button("이 페이지 모두 지우기…") { replacement = .clearPage }
          Button("세 페이지 모두 지우기…") { replacement = .clearAll }
        }
        .labelStyle(.iconOnly).menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .disabled(deck.saving)
      }
      HStack {
        knob(0)
        Spacer()
        knob(1)
      }
      Grid(horizontalSpacing: 10, verticalSpacing: 10) {
        ForEach(0..<3, id: \.self) { row in
          GridRow { ForEach(ControlID.keys[row * 3..<row * 3 + 3]) { key($0) } }
        }
      }
      if deck.config.isEmpty(page: deck.page) {
        Button("추천 배치로 채우기") { deck.config.fillWithSuggestion(page: deck.page) }
      }
      Spacer(minLength: 0)
      saveBar
    }
    .padding(20)
    .confirmationDialog(
      replacementTitle, isPresented: Binding(get: { replacement != nil }, set: { if !$0 { replacement = nil } }), presenting: replacement
    ) { change in
      Button(change == .suggestion ? "채우기" : "모두 지우기", role: change == .suggestion ? nil : .destructive) { apply(change) }
      Button("취소", role: .cancel) {}
    } message: { change in
      Text((change == .suggestion ? "이 페이지에 정해 둔 키가 추천 배치로 바뀝니다." : "키와 노브가 모두 '없음'이 됩니다.") + " 키패드에는 저장을 눌러야 반영됩니다.")
    }
  }

  private var replacementTitle: String {
    switch replacement {
    case .clearAll: return "세 페이지를 모두 지울까요?"
    case .clearPage: return "페이지 \(deck.page + 1)을 모두 지울까요?"
    default: return "페이지 \(deck.page + 1)을 추천 배치로 바꿀까요?"
    }
  }

  private func apply(_ change: Replacement) {
    switch change {
    case .suggestion: deck.config.fillWithSuggestion(page: deck.page)
    case .clearPage: deck.config.clear(pages: deck.page..<deck.page + 1)
    case .clearAll: deck.config.clear(pages: 0..<DeckConfig.pageCount)
    }
  }

  private var saveBar: some View {
    let count = deck.config.pending.count
    return VStack(spacing: 6) {
      Button(deck.saving ? "저장하는 중…" : count == 0 ? "키패드에 저장" : "키패드에 저장 (\(count)개)") {
        if deck.firstOverwrites > 0 { confirming = true } else { deck.save() }
      }
      .buttonStyle(.borderedProminent)
      .disabled(!deck.connected || deck.saving || count == 0)
      if !deck.connected {
        Text("저장할 때만 USB로 연결하세요").font(.caption).foregroundStyle(.secondary)
      }
    }
    .confirmationDialog("키패드에 저장할까요?", isPresented: $confirming) {
      Button("저장") { deck.save() }
      Button("취소", role: .cancel) {}
    } message: {
      Text("\(deck.firstOverwrites)개 자리에 원래 들어 있던 설정은 지워집니다. 이 키패드는 설정을 읽어 올 수 없어 되돌릴 수 없습니다.")
    }
  }

  private func key(_ control: ControlID) -> some View {
    let binding = deck.config[deck.page, control]
    return Button { deck.selected = control } label: {
      VStack(spacing: 4) {
        ControlIcon(binding: binding, size: 30)
        Text(binding?.shownTitle ?? "그대로")
          .font(.caption2).lineLimit(1)
          .foregroundStyle(binding == nil ? .tertiary : .secondary)
      }
      .padding(6)
      .frame(maxWidth: .infinity).frame(height: 72)
      .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.08)))
      .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(ring(control), lineWidth: 2))
      .overlay(alignment: .topTrailing) { pendingDot(control).padding(7) }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(describe(control))
  }

  private func knob(_ index: Int) -> some View {
    HStack(spacing: 6) {
      ForEach(ControlID.knobs[index]) { control in
        let diameter: CGFloat = control == ControlID.knobs[index][1] ? 56 : 32
        Button { deck.selected = control } label: {
          ControlIcon(binding: deck.config[deck.page, control], size: diameter * 0.5)
            .frame(width: diameter, height: diameter)
            .background(Circle().fill(Color.primary.opacity(0.08)))
            .overlay(Circle().strokeBorder(ring(control), lineWidth: 2))
            .overlay(alignment: .topTrailing) { pendingDot(control) }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(describe(control))
      }
    }
  }

  /// Chosen here, not on the keypad yet.
  @ViewBuilder private func pendingDot(_ control: ControlID) -> some View {
    if deck.config.isPending(deck.page, control) { Circle().fill(.orange).frame(width: 7, height: 7) }
  }

  private func describe(_ control: ControlID) -> String {
    let title = deck.config[deck.page, control]?.shownTitle ?? "그대로 둠"
    return "\(control.label), \(title)" + (deck.config.isPending(deck.page, control) ? ", 저장 안 됨" : "")
  }

  private func ring(_ control: ControlID) -> Color { deck.selected == control ? .accentColor : .clear }
}

private struct ControlIcon: View {
  let binding: KeyBinding?
  let size: CGFloat

  var body: some View {
    Group {
      if let path = binding?.iconPath {
        Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable()
      } else {
        Image(systemName: binding?.shownSymbol ?? "circle.dashed")
          .font(.system(size: size * 0.7, weight: .medium))
          .foregroundStyle(binding == nil ? .tertiary : .primary)
      }
    }
    .frame(width: size, height: size)
  }
}
