import Foundation

/// The commands of the keypad's configuration interface (CH57x, USB 1189:8890).
/// The protocol comes from the open-source tools ch57x-keyboard-tool and
/// MINIKeyboardApple. The keypad answers none of these commands.
enum KeypadPackets {
  static let reportID: UInt8 = 3
  static let reportLength = 64

  /// The reports that store one control: begin, the action, save.
  static func reports(for action: KeypadAction, control: ControlID, page: Int) -> [[UInt8]] {
    let layer = UInt8(page + 1)
    let slot = DeckConfig.Slot(page: page, control: control)
    return ([[0xFE, layer, 1, 1]] + body(action, slot: slot) + [[0xAA, 0xAA]]).map { payload in
      let report = [reportID] + payload
      return report + [UInt8](repeating: 0, count: reportLength - report.count)
    }
  }

  private static func body(_ action: KeypadAction, slot: DeckConfig.Slot) -> [[UInt8]] {
    let number = slot.control.number
    func type(_ kind: UInt8) -> UInt8 { UInt8(slot.page + 1) << 4 | kind }
    switch action {
    case .off:
      return [[number, type(1), 0]]
    case .keys(let strokes):
      let count = UInt8(strokes.count)
      // The keypad expects an empty stroke before the first.
      return [[number, type(1), count, 0]]
        + strokes.enumerated().map { [number, type(1), count, UInt8($0 + 1), $1.modifiers, $1.usage] }
    case .mac:
      return body(slot.held(action), slot: slot)
    case .media(let key):
      return [[number, type(2), key.usage, 0]]
    case .mouse(let action):
      let (buttons, wheel): (UInt8, UInt8)
      switch action {
      case .click: (buttons, wheel) = (1, 0)
      case .rightClick: (buttons, wheel) = (2, 0)
      case .middleClick: (buttons, wheel) = (4, 0)
      case .wheelUp: (buttons, wheel) = (0, 1)
      case .wheelDown: (buttons, wheel) = (0, 0xFF)
      }
      return [[number, type(3), buttons, 0, 0, wheel]]
    }
  }
}
