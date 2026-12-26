import AppKit
import OSLog
#if canImport(Sparkle)
import Sparkle

/// Updates the app from this project's GitHub releases (rule://release).
/// Sparkle checks once a day and when asked, and installs only what carries
/// the signature of `SUPublicEDKey`. What it finds goes to `onStatus`, so the
/// window tells it without a dialog.
final class Updater: NSObject, SPUUpdaterDelegate, SPUStandardUserDriverDelegate {
  private static let log = Logger(subsystem: "com.uk.deck", category: "update")

  var onStatus: (UpdateStatus) -> Void = { _ in }
  private lazy var controller = SPUStandardUpdaterController(
    startingUpdater: true, updaterDelegate: self, userDriverDelegate: self)

  /// Asks for the latest version right away, without showing anything.
  func start() {
    guard !controller.updater.sessionInProgress else { return }
    onStatus(.checking)
    controller.updater.checkForUpdateInformation()
  }

  /// A menu bar app is rarely in front: without this the answer opens behind other windows.
  func check() {
    Self.log.notice("asked")
    NSApp.activate(ignoringOtherApps: true)
    controller.checkForUpdates(nil)
  }

  func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
    report(.available(item.displayVersionString))
  }

  func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: any Error) { report(.current) }

  func updater(_ updater: SPUUpdater, didAbortWithError error: any Error) {
    // "No update" also ends here, after `updaterDidNotFindUpdate`; so does cancelling.
    let code = (error as NSError).code
    if code == Int(SUError.noUpdateError.rawValue) || code == Int(SUError.installationCanceledError.rawValue) { return }
    report(.failed)
  }

  var supportsGentleScheduledUpdateReminders: Bool { true }

  func standardUserDriverWillHandleShowingUpdate(
    _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
  ) {
    if handleShowingUpdate { NSApp.activate(ignoringOtherApps: true) }
  }

  private func report(_ status: UpdateStatus) {
    Self.log.notice("\(UpdateStatus.version, privacy: .public): \(status.text, privacy: .public)")
    DispatchQueue.main.async { self.onStatus(status) }
  }
}
#else
/// `make swift-check` type-checks without the Sparkle package.
final class Updater: NSObject {
  var onStatus: (UpdateStatus) -> Void = { _ in }
  func start() {}
  func check() {}
}
#endif
