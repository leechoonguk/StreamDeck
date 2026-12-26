import SwiftUI

private enum ActionKind: String, CaseIterable {
  case keep = "바꾸지 않음", keys = "단축키 누르기", mac = "앱·웹·문구·타이머", media = "음악·볼륨", mouse = "마우스", off = "아무것도 안 함"

  init(_ action: KeypadAction?) {
    switch action {
    case nil: self = .keep
    case .off: self = .off
    case .keys: self = .keys
    case .media: self = .media
    case .mouse: self = .mouse
    case .mac: self = .mac
    }
  }

  /// What a newly chosen kind starts with.
  var initial: KeypadAction? {
    switch self {
    case .keep: return nil
    case .off: return .off
    case .keys: return .keys([KeyStroke(modifiers: KeyStroke.command, usage: KeyStroke.keys[0].usage)])
    case .media: return .media(.playPause)
    case .mouse: return .mouse(.click)
    case .mac: return .mac([MacStep(kind: .app)])
    }
  }
}

/// What the selected control sends, its name and its icon.
struct ControlEditor: View {
  @ObservedObject var deck: DeckController
  /// Fixed while the editor is open: text may still arrive after the user turned to another page.
  let page: Int
  let control: ControlID

  private var slot: DeckConfig.Slot { DeckConfig.Slot(page: page, control: control) }
  private var binding: KeyBinding? { deck.config[page, control] }

  var body: some View {
    Form {
      Section("페이지 \(page + 1) · \(control.label)") {
        Picker("할 일", selection: kind) { ForEach(kinds, id: \.self) { Text($0.rawValue) } }
        detail
      }
      if binding != nil {
        Section("표시") {
          TextField("이름", text: text(\.title), prompt: Text(binding?.action.title ?? ""))
          SymbolPicker(shown: binding?.shownSymbol ?? "", symbol: text(\.symbol))
        }
      }
      if let stored = deck.config.stored(slot) {
        Section {
          LabeledContent("지금 키패드에는") {
            HStack {
              Text(stored == .keys([slot.signal]) ? "맥에 보내는 신호" : stored.title).foregroundStyle(.secondary)
              Button("다시 저장") { deck.config.writeAgain(slot) }
                .help("키패드가 다르게 동작하면 다음 저장 때 이 자리를 다시 씁니다")
                .disabled(binding == nil)
            }
          }
        }
      }
    }
    .formStyle(.grouped)
  }

  private var untouchedText: String {
    if deck.config.stored(slot) == .keys([slot.signal]) { return "지금은 눌러도 아무 일이 없습니다. 할 일을 새로 정해 주세요." }
    return deck.config.isOverwritten(slot) ? "키패드에는 전에 저장한 설정이 남아 있습니다." : "키패드에 원래 들어 있는 설정을 건드리지 않습니다."
  }

  /// What was overwritten cannot be left as it was.
  private var kinds: [ActionKind] {
    ActionKind.allCases.filter { $0 != .keep || binding == nil || !deck.config.isOverwritten(slot) }
  }

  @ViewBuilder private var detail: some View {
    switch binding?.action {
    case nil:
      Text(untouchedText)
        .foregroundStyle(.secondary)
    case .off:
      Text("눌러도 아무 일이 없습니다.").foregroundStyle(.secondary)
    case .keys(let strokes):
      ForEach(strokes.indices, id: \.self) { index in
        LabeledContent(strokes.count == 1 ? "키" : "\(index + 1)번째 키") {
          HStack {
            StrokeEditor(stroke: strokes[index]) { set(.keys(replacing(strokes, index, $0))) }
            if strokes.count > 1 {
              Button("지우기", systemImage: "minus.circle") { set(.keys(strokes.enumerated().filter { $0.offset != index }.map(\.element))) }
                .labelStyle(.iconOnly).buttonStyle(.borderless)
            }
          }
        }
      }
      if strokes.count < KeypadAction.maxStrokes {
        Button("이어서 누를 키 추가") { set(.keys(strokes + [strokes[strokes.count - 1]])) }
      }
    case .mac(let steps):
      MacStepsEditor(steps: steps) { setSteps($0, from: steps) }
      if steps.contains(where: \.isEmpty) {
        Label("아직 비어 있습니다. 채워야 키패드에 저장됩니다.", systemImage: "exclamationmark.circle").foregroundStyle(.orange)
      }
      Toggle("맥을 켤 때 스트림덱 열기", isOn: Binding(get: { LoginItem.isOn }, set: deck.setOpensAtLogin))
      Button("지금 실행해 보기") { deck.perform(steps) }.disabled(steps.contains(where: \.isEmpty))
    case .media(let key):
      Picker("키", selection: Binding(get: { key }, set: { set(.media($0)) })) {
        ForEach(MediaKey.allCases, id: \.self) { Text($0.label) }
      }
    case .mouse(let action):
      Picker("동작", selection: Binding(get: { action }, set: { set(.mouse($0)) })) {
        ForEach(MouseAction.allCases, id: \.self) { Text($0.label) }
      }
    }
  }

  private var kind: Binding<ActionKind> {
    Binding(
      get: { ActionKind(binding?.action) },
      set: { new in
        // A new kind starts with its own name and icon.
        guard new != ActionKind(binding?.action) else { return }
        deck.config[page, control] = new.initial.map { KeyBinding(action: $0) }
      })
  }

  private func text(_ field: WritableKeyPath<KeyBinding, String>) -> Binding<String> {
    Binding(
      get: { binding?[keyPath: field] ?? "" },
      set: { deck.config[page, control]?[keyPath: field] = $0 })
  }

  /// A single step of another kind starts with its own name and icon.
  private func setSteps(_ new: [MacStep], from old: [MacStep]) {
    if old.count == 1, new.count == 1, old[0].kind != new[0].kind {
      deck.config[page, control] = KeyBinding(action: .mac(new))
    } else {
      set(.mac(new))
    }
  }

  private func set(_ action: KeypadAction) { deck.config[page, control]?.action = action }

  private func replacing(_ strokes: [KeyStroke], _ index: Int, _ stroke: KeyStroke) -> [KeyStroke] {
    var strokes = strokes
    strokes[index] = stroke
    return strokes
  }
}
