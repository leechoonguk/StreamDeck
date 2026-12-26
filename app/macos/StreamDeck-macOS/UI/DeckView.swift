import AppKit
import SwiftUI

/// The keypad and saving on the left, what the selected control does on the right.
struct DeckView: View {
  static let size = CGSize(width: 860, height: 570)

  @ObservedObject var deck: DeckController
  @State private var confirming = false
  @State private var preset: DeckPreset?
  @State private var clearing = false

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 0) {
        pad.frame(width: 420)
        Divider()
        ControlEditor(deck: deck, page: deck.page, control: deck.selected).id("\(deck.page)-\(deck.selected.rawValue)")
      }
      Divider()
      HStack(spacing: 6) {
        Text("스트림덱 \(UpdateStatus.version)")
        if !deck.update.text.isEmpty { Text("· \(deck.update.text)") }
        Spacer()
        Button(deck.update.buttonTitle) { deck.checkForUpdates() }.controlSize(.small)
      }
      .font(.caption).foregroundStyle(.secondary)
      .padding(.horizontal, 20).padding(.vertical, 6)
      if let message = deck.message {
        Divider()
        HStack {
          Text(message).font(.callout)
          Spacer()
          if let file = deck.keptFile {
            Button("Finder에서 보기") { NSWorkspace.shared.activateFileViewerSelecting([file]) }
          }
          Button("닫기") { deck.closeMessage() }
        }
        .padding(10)
      }
    }
    .frame(minWidth: 820, minHeight: 510)
    .alert("맥을 켤 때 스트림덱도 열까요?", isPresented: $deck.asksAboutLogin) {
      Button("열기") { deck.setOpensAtLogin(true) }
      Button("나중에", role: .cancel) {}
    } message: {
      Text("앱이나 웹사이트를 여는 키는 스트림덱이 켜져 있어야 동작합니다.")
    }
  }

  private var pad: some View {
    VStack(spacing: 14) {
      HStack(spacing: 6) {
        Picker("페이지", selection: $deck.page) {
          ForEach(0..<DeckConfig.pageCount, id: \.self) { page in
            Text("페이지 \(page + 1)" + (deck.config.hasPending(page: page) ? " •" : "")).tag(page)
          }
        }
        .pickerStyle(.segmented).labelsHidden().fixedSize()
        Spacer()
        Circle().fill(deck.connected ? .green : .secondary).frame(width: 7, height: 7)
        Text(deck.connected ? "USB 연결됨" : "USB 연결 안 됨").font(.callout).foregroundStyle(.secondary)
      }
      KeypadView(deck: deck)
      HStack {
        presetMenu("추천 배치")
        Button("모두 지우기…") { clearing = true }
        Spacer()
        Button("되돌리기", systemImage: "arrow.uturn.backward") { deck.undoManager.undo() }
          .disabled(!deck.undoManager.canUndo)
          .help("마지막으로 바꾼 것을 되돌립니다 (⌘Z)")
      }
      .disabled(deck.saving)
      Spacer(minLength: 0)
      status
    }
    .padding(20)
    .confirmationDialog(
      "페이지 \(deck.page + 1)을 '\(preset?.name ?? "")' 배치로 바꿀까요?",
      isPresented: Binding(get: { preset != nil }, set: { if !$0 { preset = nil } }), presenting: preset
    ) { preset in
      Button("채우기") { deck.config.fill(page: deck.page, with: preset) }
      Button("취소", role: .cancel) {}
    } message: { preset in
      Text((preset.note.isEmpty ? "" : preset.note + "\n") + "이 페이지에 정해 둔 키가 바뀝니다. 키패드에는 저장을 눌러야 반영됩니다.")
    }
    .confirmationDialog("어디를 지울까요?", isPresented: $clearing) {
      Button("페이지 \(deck.page + 1)만 지우기", role: .destructive) { deck.config.clear(pages: deck.page..<deck.page + 1) }
      Button("세 페이지 모두 지우기", role: .destructive) { deck.config.clear(pages: 0..<DeckConfig.pageCount) }
      Button("취소", role: .cancel) {}
    } message: {
      Text("키와 노브가 아무 일도 하지 않게 됩니다. 키패드에는 저장을 눌러야 반영됩니다.")
    }
    .confirmationDialog("키패드에 저장할까요?", isPresented: $confirming) {
      Button("저장") { deck.save() }
      Button("취소", role: .cancel) {}
    } message: {
      Text("\(deck.firstOverwrites)개 자리에 원래 들어 있던 설정은 지워집니다. 이 키패드는 설정을 읽어 올 수 없어 되돌릴 수 없습니다.")
    }
  }

  private func presetMenu(_ title: String) -> some View {
    Menu(title) {
      ForEach(DeckPreset.all) { choice in Button(choice.name + "…") { preset = choice } }
    }
    .fixedSize()
  }

  /// What to do next: start, save, or nothing.
  @ViewBuilder private var status: some View {
    let count = deck.config.pending.count
    if count > 0 {
      let pages = (0..<DeckConfig.pageCount).filter(deck.config.hasPending).map { "\($0 + 1)" }.joined(separator: ", ")
      card(.orange) {
        VStack(alignment: .leading, spacing: 2) {
          Text("아직 키패드에 없는 변경 \(count)개").font(.headline)
          Text(deck.connected ? "페이지 \(pages) · 저장해야 키패드에서 동작합니다" : "페이지 \(pages) · USB 케이블로 연결하면 저장할 수 있습니다")
            .font(.caption).foregroundStyle(.secondary)
        }
        Spacer()
        Button(deck.saving ? "저장하는 중…" : "키패드에 저장") {
          if deck.firstOverwrites > 0 { confirming = true } else { deck.save() }
        }
        .buttonStyle(.borderedProminent).controlSize(.large)
        .disabled(!deck.connected || deck.saving)
      }
    } else if let empty = deck.config.incomplete.first {
      card(.orange) {
        VStack(alignment: .leading, spacing: 2) {
          Text("할 일이 비어 있는 키 \(deck.config.incomplete.count)개").font(.headline)
          Text("페이지 \(empty.page + 1) \(empty.control.label)").font(.caption).foregroundStyle(.secondary)
        }
        Spacer()
        Button("채우러 가기") { (deck.page, deck.selected) = (empty.page, empty.control) }
      }
    } else if deck.config.isUntouched {
      card(.accentColor) {
        VStack(alignment: .leading, spacing: 2) {
          Text("어디서부터 할까요?").font(.headline)
          Text("추천 배치로 시작하거나, 키를 눌러 할 일을 정하세요").font(.caption).foregroundStyle(.secondary)
        }
        Spacer()
        presetMenu("추천 배치로 시작")
      }
    } else {
      HStack {
        Label("모두 키패드에 저장돼 있습니다", systemImage: "checkmark.circle.fill").font(.callout).foregroundStyle(.secondary)
        Spacer()
        Button(deck.saving ? "저장하는 중…" : "모두 다시 저장") { deck.save() }
          .disabled(!deck.connected || deck.saving)
          .help("키패드가 화면과 다르게 동작할 때, 정한 키를 모두 다시 씁니다")
      }
      .frame(height: 44)
    }
  }

  private func card(_ tint: Color, @ViewBuilder _ content: () -> some View) -> some View {
    HStack(content: content)
      .padding(12)
      .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(tint.opacity(0.16)))
  }
}
