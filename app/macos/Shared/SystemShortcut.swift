import Foundation

/// Shortcuts of macOS itself, which a user may have changed in System Settings.
enum SystemShortcut: Int, CaseIterable {
  case captureArea = 31, windows = 32, search = 64, spaceLeft = 79, spaceRight = 81, captureTool = 184

  /// What macOS uses until it is changed.
  var standard: String {
    switch self {
    case .captureArea: return "⌃⇧⌘4"
    case .windows: return "⌃↑"
    case .search: return "⌘Space"
    case .spaceLeft: return "⌃←"
    case .spaceRight: return "⌃→"
    case .captureTool: return "⇧⌘5"
    }
  }

  /// The one set on this Mac. The sandboxed widget cannot see it and gets the standard one.
  var stroke: KeyStroke {
    let all = CFPreferencesCopyAppValue("AppleSymbolicHotKeys" as CFString, "com.apple.symbolichotkeys" as CFString)
    let entry = (all as? [String: Any])?[String(rawValue)] as? [String: Any]
    return entry.flatMap(Self.stroke(from:)) ?? KeyStroke(standard)!
  }

  /// `value.parameters` holds a character, a Mac key code and Cocoa modifier flags.
  static func stroke(from entry: [String: Any]) -> KeyStroke? {
    guard (entry["enabled"] as? NSNumber)?.boolValue == true,
      let parameters = (entry["value"] as? [String: Any])?["parameters"] as? [NSNumber], parameters.count == 3,
      let key = KeyStroke.keys.first(where: { Int($0.macCode) == parameters[1].intValue })
    else { return nil }
    let flags: [(Int, UInt8)] = [
      (1 << 17, KeyStroke.shift), (1 << 18, KeyStroke.control), (1 << 19, KeyStroke.option), (1 << 20, KeyStroke.command),
    ]
    let modifiers = flags.reduce(UInt8(0)) { parameters[2].intValue & $1.0 != 0 ? $0 | $1.1 : $0 }
    return KeyStroke(modifiers: modifiers, usage: key.usage)
  }
}
