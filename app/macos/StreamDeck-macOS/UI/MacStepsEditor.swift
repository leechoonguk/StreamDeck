import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// What the Mac does when the control is pressed: one thing, or several in order.
struct MacStepsEditor: View {
  let steps: [MacStep]
  let onChange: ([MacStep]) -> Void
  @State private var shortcutNames: [String] = []

  var body: some View {
    ForEach(steps.indices, id: \.self) { index in
      HStack {
        Picker("할 일", selection: Binding(get: { steps[index].kind }, set: { set(index, MacStep(kind: $0, value: $0 == .timer ? "25" : "")) })) {
          ForEach(MacStep.Kind.allCases, id: \.self) { Text($0.label).tag($0) }
        }
        .labelsHidden().fixedSize()
        Spacer()
        value(index)
        if steps.count > 1 {
          Button("지우기", systemImage: "minus.circle") { onChange(steps.enumerated().filter { $0.offset != index }.map(\.element)) }
            .labelStyle(.iconOnly).buttonStyle(.borderless)
        }
      }
    }
    Button("이어서 할 일 추가") { onChange(steps + [MacStep(kind: .app)]) }
    Text("스트림덱이 켜져 있을 때 동작합니다.")
      .font(.caption).foregroundStyle(.secondary)
      .task {
        shortcutNames = await Task.detached { MacRunner.shortcutNames() }.value
      }
  }

  @ViewBuilder private func value(_ index: Int) -> some View {
    let step = steps[index]
    switch step.kind {
    case .app, .quit, .file:
      Button(step.value.isEmpty ? "고르기…" : step.name) { choose(index) }
    case .url:
      TextField("주소", text: Binding(get: { step.value }, set: { set(index, MacStep(kind: .url, value: $0)) }), prompt: Text("example.com"))
        .labelsHidden()
    case .shortcut:
      Picker("단축어", selection: Binding(get: { step.value }, set: { set(index, MacStep(kind: .shortcut, value: $0)) })) {
        if !shortcutNames.contains(step.value) { Text(step.value.isEmpty ? "고르기…" : step.value).tag(step.value) }
        ForEach(shortcutNames, id: \.self) { Text($0).tag($0) }
      }
      .labelsHidden().fixedSize()
    case .text:
      PhraseEditor(text: Binding(get: { step.value }, set: { set(index, MacStep(kind: .text, value: $0)) }))
        .frame(height: 58)
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.primary.opacity(0.15)))
        .help("누르면 클립보드에 들어갑니다. 암호화되지 않으니 비밀번호는 넣지 마세요.")
    case .timer:
      Picker("시간", selection: Binding(get: { step.minutes ?? 25 }, set: { set(index, MacStep(kind: .timer, value: "\($0)")) })) {
        ForEach(Self.minutes, id: \.self) { Text("\($0)분").tag($0) }
      }
      .labelsHidden().fixedSize()
    }
  }

  private static let minutes = [1, 3, 5, 10, 15, 20, 25, 30, 45, 50, 60, 90, 120]

  private func choose(_ index: Int) {
    let panel = NSOpenPanel()
    let kind = steps[index].kind
    if kind == .file {
      panel.canChooseDirectories = true
    } else {
      panel.allowedContentTypes = [.application]
      panel.directoryURL = URL(fileURLWithPath: "/Applications")
    }
    guard panel.runModal() == .OK, let url = panel.url else { return }
    set(index, MacStep(kind: kind, value: url.path))
  }

  private func set(_ index: Int, _ step: MacStep) {
    var steps = steps
    steps[index] = step
    onChange(steps)
  }
}
