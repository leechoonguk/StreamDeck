import Foundation

/// One thing the Mac does for a control; the keypad only sends the signal.
struct MacStep: Codable, Equatable {
  enum Kind: String, Codable, CaseIterable {
    case app, quit, file, url, shortcut, text, timer

    var label: String {
      switch self {
      case .app: return "앱 열기"
      case .quit: return "앱 종료"
      case .file: return "파일·폴더 열기"
      case .url: return "웹사이트 열기"
      case .shortcut: return "단축어 실행"
      case .text: return "문구 복사"
      case .timer: return "타이머"
      }
    }

    var symbol: String {
      switch self {
      case .app: return "app.fill"
      case .quit: return "xmark.app.fill"
      case .file: return "folder.fill"
      case .url: return "globe"
      case .shortcut: return "wand.and.stars"
      case .text: return "text.quote"
      case .timer: return "timer"
      }
    }
  }

  var kind: Kind
  /// A path, an address, the name of a shortcut, a text or a number of minutes.
  var value = ""

  var name: String {
    switch kind {
    case .app, .quit: return URL(fileURLWithPath: value).deletingPathExtension().lastPathComponent
    case .file: return URL(fileURLWithPath: value).lastPathComponent
    case .url: return url?.host() ?? value
    case .shortcut: return value
    case .text:
      let line = value.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
      return line.count > 20 ? line.prefix(20) + "…" : line
    case .timer: return "\(value)분 타이머"
    }
  }

  var title: String {
    if value.isEmpty { return kind.label }
    return kind == .quit ? "\(name) 종료" : name
  }

  /// Whole minutes of a timer.
  var minutes: Int? { kind == .timer ? Int(value).flatMap { $0 > 0 ? $0 : nil } : nil }

  /// A timer shows its minutes, so two of them differ where names do not fit.
  var symbol: String { minutes.map { $0 <= 50 ? "\($0).circle" : "timer" } ?? kind.symbol }

  /// Nothing to do yet.
  var isEmpty: Bool { value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

  /// The address, with https:// when the user typed none.
  var url: URL? {
    let text = value.trimmingCharacters(in: .whitespaces)
    return text.isEmpty ? nil : URL(string: text.contains("://") ? text : "https://" + text)
  }
}
