import Foundation

/// The one timer a key can start. It counts to a moment, not by ticks, so sleep does not stretch it.
struct Countdown: Codable, Equatable {
  private(set) var minutes = 0
  private(set) var end: Date?

  var isRunning: Bool { end != nil }

  /// Starts it, or stops it when the same length is already running. True when it started.
  mutating func toggle(minutes: Int, now: Date) -> Bool {
    if isRunning && self.minutes == minutes {
      stop()
      return false
    }
    self.minutes = minutes
    end = now.addingTimeInterval(Double(minutes) * 60)
    return true
  }

  mutating func stop() { end = nil }

  /// "24:59" or "1:04:59", rounded up so a new timer shows its full length.
  func remaining(at now: Date) -> String? {
    guard let end else { return nil }
    let seconds = max(0, Int(end.timeIntervalSince(now).rounded(.up)))
    let tail = String(format: "%02d:%02d", seconds % 3600 / 60, seconds % 60)
    return seconds < 3600 ? tail : "\(seconds / 3600):\(tail)"
  }

  /// What to say when it is over; the Mac may have slept, or the app been closed, at that moment.
  func overText(at now: Date) -> String {
    let late = end.map { Int(now.timeIntervalSince($0) / 60) } ?? 0
    return late < 1 ? "\(minutes)분이 지났습니다" : "\(minutes)분 타이머가 \(late)분 전에 끝났습니다"
  }

  func isOver(at now: Date) -> Bool { end.map { now >= $0 } ?? false }
}
