import Foundation

/// One key with its modifiers, as the keypad sends it: USB HID codes, not the Mac's own.
struct KeyStroke: Codable, Equatable {
  /// HID modifier bits (left-hand keys).
  static let control: UInt8 = 1, shift: UInt8 = 2, option: UInt8 = 4, command: UInt8 = 8
  static let marks: [(bit: UInt8, mark: String)] = [(control, "⌃"), (option, "⌥"), (shift, "⇧"), (command, "⌘")]

  var modifiers: UInt8 = 0
  var usage: UInt8

  var label: String {
    let prefix = Self.marks.filter { modifiers & $0.bit != 0 }.map(\.mark).joined()
    return prefix + (Self.keys.first { $0.usage == usage }?.name ?? "?")
  }

  init(modifiers: UInt8 = 0, usage: UInt8) {
    self.modifiers = modifiers
    self.usage = usage
  }

  /// Reads what `label` writes, such as "⇧⌘4".
  init?(_ label: String) {
    let modifiers = label.prefix { character in Self.marks.contains { $0.mark == String(character) } }
    guard let key = Self.keys.first(where: { $0.name == label.dropFirst(modifiers.count) }) else { return nil }
    self.init(modifiers: Self.marks.reduce(0) { modifiers.contains($1.mark) ? $0 | $1.bit : $0 }, usage: key.usage)
  }

  struct Key {
    let name: String
    let usage: UInt8
    /// The Mac's virtual key code, to record a key by pressing it.
    let macCode: UInt16
  }

  /// Every key that can be stored (over Bluetooth the keypad reports usages up
  /// to 0x65 only, so no F13 and above), in the order the picker lists them.
  static let keys: [Key] = {
    func run(_ names: [String], from usage: UInt8, _ codes: [UInt16]) -> [Key] {
      zip(names, codes).enumerated().map { Key(name: $1.0, usage: usage + UInt8($0), macCode: $1.1) }
    }
    return run("ABCDEFGHIJKLMNOPQRSTUVWXYZ".map(String.init), from: 4, [
      0, 11, 8, 2, 14, 3, 5, 4, 34, 38, 40, 37, 46, 45, 31, 35, 12, 15, 1, 17, 32, 9, 13, 7, 16, 6,
    ])
      + run("1234567890".map(String.init), from: 30, [18, 19, 20, 21, 23, 22, 26, 28, 25, 29])
      + run(["↩", "⎋", "⌫", "⇥", "Space", "-", "=", "[", "]", "\\"], from: 40, [36, 53, 51, 48, 49, 27, 24, 33, 30, 42])
      + run([";", "'", "`", ",", ".", "/"], from: 51, [41, 39, 50, 43, 47, 44])
      + run(["↖", "⇞", "⌦", "↘", "⇟", "→", "←", "↓", "↑"], from: 74, [115, 116, 117, 119, 121, 124, 123, 125, 126])
      + run((1...12).map { "F\($0)" }, from: 58, [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111])
  }()
}
