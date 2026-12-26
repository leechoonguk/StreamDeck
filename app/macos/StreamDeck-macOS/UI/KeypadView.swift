import AppKit
import SwiftUI

/// The keypad as it lies on the desk: nine keys, the two knobs on the right.
/// Drag a control onto another to swap them.
struct KeypadView: View {
  @ObservedObject var deck: DeckController

  var body: some View {
    HStack(spacing: 14) {
      Grid(horizontalSpacing: 8, verticalSpacing: 8) {
        ForEach(0..<3, id: \.self) { row in
          GridRow { ForEach(ControlID.keys[row * 3..<row * 3 + 3]) { key($0) } }
        }
      }
      VStack {
        Spacer(minLength: 0)
        knob(0)
        Spacer(minLength: 0)
        knob(1)
        Spacer(minLength: 0)
      }
    }
    .frame(height: 232)
  }

  private func key(_ control: ControlID) -> some View {
    let binding = deck.config[deck.page, control]
    let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
    return cell(control) {
      VStack(spacing: 4) {
        ControlIcon(binding: binding, size: 30)
        Text(binding?.shownTitle ?? "–")
          .font(.caption2).lineLimit(1)
          .foregroundStyle(binding == nil ? .tertiary : .secondary)
      }
      .padding(6)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(shape.fill(Color.primary.opacity(0.08)))
      .overlay(shape.strokeBorder(ring(control), lineWidth: 2))
      .overlay(alignment: .topTrailing) { pendingDot(control).padding(7) }
      .contentShape(shape)
    }
  }

  /// Turn left, press, turn right.
  private func knob(_ index: Int) -> some View {
    HStack(spacing: 4) {
      ForEach(ControlID.knobs[index]) { control in
        let diameter: CGFloat = control == ControlID.knobs[index][1] ? 50 : 30
        cell(control) {
          ControlIcon(binding: deck.config[deck.page, control], size: diameter * 0.5)
            .frame(width: diameter, height: diameter)
            .background(Circle().fill(Color.primary.opacity(0.08)))
            .overlay(Circle().strokeBorder(ring(control), lineWidth: 2))
            .overlay(alignment: .topTrailing) { pendingDot(control) }
            .contentShape(Circle())
        }
      }
    }
  }

  /// A tap gesture, not a Button: a Button on macOS swallows the drag.
  private func cell(_ control: ControlID, @ViewBuilder _ content: () -> some View) -> some View {
    content()
      .onTapGesture { deck.selected = control }
      .draggable(control.rawValue)
      .dropDestination(for: String.self) { items, _ in
        guard let from = items.first.flatMap(ControlID.init(rawValue:)), from != control else { return false }
        deck.swap(from, control)
        return true
      }
      .help(describe(control))
      .accessibilityElement()
      .accessibilityLabel(describe(control))
      .accessibilityAddTraits(.isButton)
      .accessibilityAction { deck.selected = control }
  }

  /// Chosen here, not on the keypad yet.
  @ViewBuilder private func pendingDot(_ control: ControlID) -> some View {
    if deck.config[deck.page, control]?.action.isIncomplete == true {
      Image(systemName: "exclamationmark.circle.fill").font(.caption2).foregroundStyle(.orange)
    } else if deck.config.isPending(deck.page, control) {
      Circle().fill(.orange).frame(width: 7, height: 7)
    }
  }

  private func describe(_ control: ControlID) -> String {
    let title = deck.config[deck.page, control]?.shownTitle ?? "바꾸지 않음"
    return "\(control.label): \(title)" + (deck.config.isUnsaved(deck.page, control) ? " (저장 안 됨)" : "")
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
