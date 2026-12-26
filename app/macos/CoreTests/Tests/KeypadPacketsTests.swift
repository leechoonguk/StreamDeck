import Testing

@testable import StreamDeckCore

struct KeypadPacketsTests {
  private func payloads(_ action: KeypadAction, _ control: ControlID, page: Int = 0) -> [[UInt8]] {
    KeypadPackets.reports(for: action, control: control, page: page).map { report in
      #expect(report.count == 64 && report[0] == 3)
      #expect(report.dropFirst(9).allSatisfy { $0 == 0 })
      return Array(report[1...6])
    }
  }

  /// The reports that put the letter x on the top right key of the real keypad.
  @Test func aLetterMatchesTheReportsTheKeypadTook() {
    #expect(payloads(.keys([KeyStroke(usage: 0x1B)]), .key3) == [
      [0xFE, 1, 1, 1, 0, 0], [1, 0x11, 1, 0, 0, 0], [1, 0x11, 1, 1, 0, 0x1B], [0xAA, 0xAA, 0, 0, 0, 0],
    ])
  }

  @Test func aSequenceKeepsItsOrderOnItsPage() {
    let copy = KeyStroke(modifiers: KeyStroke.command, usage: 6), paste = KeyStroke(modifiers: KeyStroke.command, usage: 25)
    #expect(payloads(.keys([copy, paste]), .key1, page: 2)[1...3] == [
      [7, 0x31, 2, 0, 0, 0], [7, 0x31, 2, 1, 8, 6], [7, 0x31, 2, 2, 8, 25],
    ])
  }

  @Test func mediaMouseAndOff() {
    #expect(payloads(.media(.volumeUp), .knob1Right)[1] == [15, 0x12, 0xE9, 0, 0, 0])
    #expect(payloads(.mouse(.wheelDown), .knob2Left)[1] == [16, 0x13, 0, 0, 0, 0xFF])
    #expect(payloads(.off, .key9, page: 1)[1] == [3, 0x21, 0, 0, 0, 0])
  }

  @Test func aMacActionStoresItsSignal() {
    #expect(payloads(.mac([MacStep(kind: .app)]), .key4)[2] == [8, 0x11, 1, 1, 13, 93])
  }

  @Test func everyControlHasItsOwnNumber() {
    #expect(Set(ControlID.allCases.map(\.number)) == Set(Array(1...9) + Array(13...18)))
  }

  /// Captured from the keypad's configuration interface.
  @Test func onlyTheKnownReportFormatIsWritten() {
    let ours: [UInt8] = [0x06, 0x00, 0xFF, 0x09, 0x01, 0xA1, 0x01, 0x85, 0x03, 0x09, 0x02, 0x15, 0x00, 0x26, 0x00, 0xFF, 0x75, 0x08, 0x95, 0x40]
    #expect(KeypadUSB.takesOurReports(ours))
    var other = ours
    other[8] = 2
    #expect(!KeypadUSB.takesOurReports(other))
    #expect(!KeypadUSB.takesOurReports([0x05, 0x01, 0x09, 0x06, 0xA1, 0x01, 0x85, 0x03]))
  }
}
