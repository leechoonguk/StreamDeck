import Foundation

/// One thing the Mac does for a control; the keypad only sends the signal.
struct MacStep: Codable, Equatable {
  enum Kind: String, Codable, CaseIterable {
    case app, quit, file, url, shortcut

    var label: String {
      switch self {
      case .app: return "앱 열기"
      case .quit: return "앱 종료"
      case .file: return "파일·폴더 열기"
      case .url: return "웹사이트 열기"
      case .shortcut: return "단축어 실행"
      }
    }

    var symbol: String {
      switch self {
      case .app: return "app.fill"
      case .quit: return "xmark.app.fill"
      case .file: return "folder.fill"
      case .url: return "globe"
      case .shortcut: return "wand.and.stars"
      }
    }
  }

  var kind: Kind
  /// A path, an address or the name of a shortcut.
  var value = ""

  var name: String {
    switch kind {
    case .app, .quit: return URL(fileURLWithPath: value).deletingPathExtension().lastPathComponent
    case .file: return URL(fileURLWithPath: value).lastPathComponent
    case .url: return url?.host() ?? value
    case .shortcut: return value
    }
  }

  var title: String {
    if value.isEmpty { return kind.label }
    return kind == .quit ? "\(name) 종료" : name
  }

  /// The address, with https:// when the user typed none.
  var url: URL? {
    let text = value.trimmingCharacters(in: .whitespaces)
    return text.isEmpty ? nil : URL(string: text.contains("://") ? text : "https://" + text)
  }
}
