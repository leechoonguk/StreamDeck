import Foundation
import ServiceManagement

/// Opening the app at login: without it, keys that open things stop after a restart.
enum LoginItem {
  private static let askedKey = "askedAboutLogin"

  static var isOn: Bool { SMAppService.mainApp.status == .enabled }

  static func set(_ on: Bool) throws {
    if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
  }

  /// True once: the question is asked a single time.
  static func shouldAsk() -> Bool {
    guard !isOn, !UserDefaults.standard.bool(forKey: askedKey) else { return false }
    UserDefaults.standard.set(true, forKey: askedKey)
    return true
  }
}
