import Foundation

/// What the window says about updates.
enum UpdateStatus: Equatable {
  case unknown, checking, current, failed
  case available(String)

  static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

  var text: String {
    switch self {
    case .unknown: return ""
    case .checking: return "확인하는 중…"
    case .current: return "최신 버전입니다"
    case .failed: return "업데이트를 확인하지 못했습니다"
    case .available(let version): return "새 버전 \(version)이 있습니다"
    }
  }

  var buttonTitle: String {
    if case .available = self { return "업데이트…" }
    return "업데이트 확인"
  }
}
