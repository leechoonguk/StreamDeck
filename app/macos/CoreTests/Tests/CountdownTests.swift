import Foundation
import Testing

@testable import StreamDeckCore

struct CountdownTests {
  private let start = Date(timeIntervalSince1970: 1_000_000)

  @Test func theSameKeyStopsAndAnotherReplaces() {
    var timer = Countdown()
    #expect(timer.toggle(minutes: 25, now: start) && timer.isRunning)
    #expect(timer.toggle(minutes: 5, now: start) && timer.minutes == 5)
    #expect(!timer.toggle(minutes: 5, now: start) && !timer.isRunning)
  }

  @Test func itCountsToAMoment() {
    var timer = Countdown()
    #expect(timer.remaining(at: start) == nil && !timer.isOver(at: start))
    _ = timer.toggle(minutes: 90, now: start)
    #expect(timer.remaining(at: start) == "1:30:00")
    #expect(timer.remaining(at: start.addingTimeInterval(1800.5)) == "1:00:00")
    #expect(timer.remaining(at: start.addingTimeInterval(5399.2)) == "00:01")
    #expect(!timer.isOver(at: start.addingTimeInterval(5399)) && timer.isOver(at: start.addingTimeInterval(9000)))
  }

  @Test func textStepsAreNamedByTheirFirstLine() {
    #expect(MacStep(kind: .text, value: "안녕하세요\n둘째 줄").title == "안녕하세요")
    #expect(MacStep(kind: .text, value: String(repeating: "가", count: 30)).title.count == 21)
    #expect(MacStep(kind: .text, value: " \n").isEmpty)
    #expect(MacStep(kind: .timer, value: "25").title == "25분 타이머" && MacStep(kind: .timer, value: "0").minutes == nil)
  }

  @Test func aLateAlarmSaysSo() throws {
    var timer = Countdown()
    _ = timer.toggle(minutes: 5, now: start)
    timer = try JSONDecoder().decode(Countdown.self, from: JSONEncoder().encode(timer))
    #expect(timer.overText(at: start.addingTimeInterval(301)) == "5분이 지났습니다")
    #expect(timer.overText(at: start.addingTimeInterval(300 + 720)) == "5분 타이머가 12분 전에 끝났습니다")
  }
}
