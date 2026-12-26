import AppKit
#if canImport(Sparkle)
import Sparkle

/// Updates the app from this project's GitHub releases (rule://release).
/// Sparkle checks once a day and when asked, and installs only what carries
/// the signature of `SUPublicEDKey`.
final class Updater: NSObject, SPUStandardUserDriverDelegate {
  private lazy var controller = SPUStandardUpdaterController(
    startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self)

  func start() { _ = controller }

  /// A menu bar app is rarely in front: bring Sparkle's window there.
  func check() {
    NSApp.activate()
    controller.checkForUpdates(nil)
  }

  var supportsGentleScheduledUpdateReminders: Bool { true }

  func standardUserDriverWillHandleShowingUpdate(
    _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
  ) {
    if handleShowingUpdate { NSApp.activate() }
  }
}
#else
/// `make swift-check` type-checks without the Sparkle package.
final class Updater: NSObject {
  func start() {}
  func check() {}
}
#endif
