import Foundation

/// Everything on the keypad that can be pressed or turned. Keys are named in
/// reading order, knobs up.
enum ControlID: String, Codable, CaseIterable, Identifiable {
  case knob1Left, knob1Press, knob1Right
  case knob2Left, knob2Press, knob2Right
  case key1, key2, key3, key4, key5, key6, key7, key8, key9

  var id: String { rawValue }

  static let keys: [ControlID] = [.key1, .key2, .key3, .key4, .key5, .key6, .key7, .key8, .key9]
  static let knobs: [[ControlID]] = [
    [.knob1Left, .knob1Press, .knob1Right], [.knob2Left, .knob2Press, .knob2Right],
  ]

  /// The number the keypad gives this control. It counts its keys down the
  /// columns from the right: measured by storing a letter in number 1.
  var number: UInt8 {
    if let index = Self.keys.firstIndex(of: self) { return [7, 4, 1, 8, 5, 2, 9, 6, 3][index] }
    return 13 + UInt8(Array(Self.knobs.joined()).firstIndex(of: self)!)
  }

  var label: String {
    if let index = Self.keys.firstIndex(of: self) {
      return ["윗줄", "가운데 줄", "아랫줄"][index / 3] + " " + ["왼쪽", "가운데", "오른쪽"][index % 3] + " 키"
    }
    let knob = Self.knobs[0].contains(self) ? "위 노브" : "아래 노브"
    switch self {
    case .knob1Left, .knob2Left: return "\(knob) 왼쪽으로 돌리기"
    case .knob1Right, .knob2Right: return "\(knob) 오른쪽으로 돌리기"
    default: return "\(knob) 누르기"
    }
  }
}

enum MediaKey: String, Codable, CaseIterable {
  case playPause, next, previous, volumeUp, volumeDown, mute

  /// HID consumer usage.
  var usage: UInt8 {
    switch self {
    case .playPause: return 0xCD
    case .next: return 0xB5
    case .previous: return 0xB6
    case .volumeUp: return 0xE9
    case .volumeDown: return 0xEA
    case .mute: return 0xE2
    }
  }

  var label: String {
    switch self {
    case .playPause: return "재생/일시정지"
    case .next: return "다음 곡"
    case .previous: return "이전 곡"
    case .volumeUp: return "볼륨 올리기"
    case .volumeDown: return "볼륨 내리기"
    case .mute: return "음소거"
    }
  }

  var symbol: String {
    switch self {
    case .playPause: return "playpause.fill"
    case .next: return "forward.fill"
    case .previous: return "backward.fill"
    case .volumeUp: return "speaker.wave.3.fill"
    case .volumeDown: return "speaker.wave.1.fill"
    case .mute: return "speaker.slash.fill"
    }
  }
}

enum MouseAction: String, Codable, CaseIterable {
  case click, rightClick, middleClick, wheelUp, wheelDown

  var label: String {
    switch self {
    case .click: return "클릭"
    case .rightClick: return "오른쪽 클릭"
    case .middleClick: return "가운데 클릭"
    case .wheelUp: return "위로 스크롤"
    case .wheelDown: return "아래로 스크롤"
    }
  }

  var symbol: String {
    switch self {
    case .wheelUp: return "arrow.up"
    case .wheelDown: return "arrow.down"
    default: return "computermouse.fill"
    }
  }
}

/// What the keypad itself can hold for a control.
enum KeypadAction: Codable, Equatable {
  static let maxStrokes = 5

  /// Sends nothing.
  case off
  /// Up to `maxStrokes` keys, one after another.
  case keys([KeyStroke])
  case media(MediaKey)
  case mouse(MouseAction)
  /// The Mac does it: the keypad sends the control's signal, this app acts on it.
  case mac([MacStep])

  var symbol: String {
    switch self {
    case .off: return "nosign"
    case .keys: return "command"
    case .media(let key): return key.symbol
    case .mouse(let action): return action.symbol
    case .mac(let steps): return steps.count == 1 ? steps[0].symbol : "square.stack.3d.up.fill"
    }
  }

  /// Something for the Mac to do was chosen but not said what: an app, an address, a text.
  var isIncomplete: Bool {
    guard case .mac(let steps) = self else { return false }
    return steps.contains(where: \.isEmpty)
  }

  /// The app whose icon stands for this action.
  var iconPath: String? {
    guard case .mac(let steps) = self, steps.count == 1, steps[0].kind == .app, !steps[0].value.isEmpty else { return nil }
    return steps[0].value
  }

  var title: String {
    switch self {
    case .off: return "없음"
    case .keys(let strokes): return strokes.map(\.label).joined(separator: " ")
    case .media(let key): return key.label
    case .mouse(let action): return action.label
    case .mac(let steps): return steps.map(\.title).joined(separator: " + ")
    }
  }
}

struct KeyBinding: Codable, Equatable {
  var title = ""
  /// SF Symbol chosen by the user; empty means the action's own.
  var symbol = ""
  var action: KeypadAction

  var shownTitle: String { title.isEmpty ? action.title : title }
  var shownSymbol: String { symbol.isEmpty ? action.symbol : symbol }
  /// The shortcut behind a name of one's own, "⌘C" for "복사".
  var shortcut: String? {
    guard case .keys = action, !title.isEmpty, title != action.title else { return nil }
    return action.title
  }
  /// Set when the app's own icon is shown instead of a symbol.
  var iconPath: String? { symbol.isEmpty ? action.iconPath : nil }
}

/// The key map as chosen here, and what of it the keypad already holds.
///
/// The keypad cannot be read back. A control without a binding is one this app
/// never touched: it keeps whatever the keypad came with.
struct DeckConfig: Codable, Equatable {
  static let pageCount = 3

  struct Slot: Hashable, Codable {
    let page: Int
    let control: ControlID

    static let all = (0..<pageCount).flatMap { page in ControlID.allCases.map { Slot(page: page, control: $0) } }

    /// The numeric keypad (usages 84...98), one key per control, by Mac key code.
    private static let signalCodes: [UInt16] = [75, 67, 78, 69, 76, 83, 84, 85, 86, 87, 88, 89, 91, 92, 82]
    private var index: Int { ControlID.allCases.firstIndex(of: control)! }

    /// The shortcut the keypad sends when the Mac has to act: three modifiers
    /// per page with a numeric keypad key, which nothing else uses.
    var signal: KeyStroke {
      let modifiers = [
        KeyStroke.control | KeyStroke.option | KeyStroke.command, KeyStroke.control | KeyStroke.option | KeyStroke.shift,
        KeyStroke.control | KeyStroke.shift | KeyStroke.command,
      ]
      return KeyStroke(modifiers: modifiers[page], usage: 84 + UInt8(index))
    }

    var signalMacCode: UInt16 { Self.signalCodes[index] }

    /// What the keypad has to hold for the action.
    func held(_ action: KeypadAction) -> KeypadAction {
      if case .mac = action { return .keys([signal]) }
      return action
    }
  }

  private var bindings = Array(repeating: [String: KeyBinding](), count: pageCount)
  private var written = Array(repeating: [String: KeypadAction](), count: pageCount)
  /// Controls to write again although the action did not change: the user asked, or a save broke off.
  private var rewrite: Set<Slot>?

  init() {}

  subscript(_ page: Int, _ control: ControlID) -> KeyBinding? {
    get { bindings[page][control.rawValue] }
    set { bindings[page][control.rawValue] = newValue }
  }

  /// What was last stored on the keypad, nil when this app never wrote it.
  func stored(_ slot: Slot) -> KeypadAction? { written[slot.page][slot.control.rawValue] }

  mutating func markStored(_ slot: Slot, _ action: KeypadAction) {
    written[slot.page][slot.control.rawValue] = slot.held(action)
    rewrite?.remove(slot)
  }

  /// The controls the Mac acts on, with what it does.
  var macSteps: [Slot: [MacStep]] {
    var found: [Slot: [MacStep]] = [:]
    for slot in Slot.all { if case .mac(let steps) = self[slot.page, slot.control]?.action { found[slot] = steps } }
    return found
  }

  func isPending(_ page: Int, _ control: ControlID) -> Bool {
    guard let action = self[page, control]?.action, !action.isIncomplete else { return false }
    let slot = Slot(page: page, control: control)
    return slot.held(action) != stored(slot) || rewrite?.contains(slot) == true
  }

  mutating func writeAgain(_ slot: Slot) { rewrite = (rewrite ?? []).union([slot]) }

  /// The setting the keypad came with is gone here.
  func isOverwritten(_ slot: Slot) -> Bool { stored(slot) != nil || rewrite?.contains(slot) == true }

  /// The keypad does something else than what is shown.
  func isUnsaved(_ page: Int, _ control: ControlID) -> Bool {
    isPending(page, control) || self[page, control]?.action.isIncomplete == true
  }

  func hasPending(page: Int) -> Bool { ControlID.allCases.contains { isPending(page, $0) } }

  /// Nothing was ever chosen here.
  var isUntouched: Bool { bindings.allSatisfy(\.isEmpty) }

  /// Controls whose action has nothing to act on yet; a save leaves them out.
  var incomplete: [Slot] { Slot.all.filter { self[$0.page, $0.control]?.action.isIncomplete == true } }

  /// What a save writes: the changes, then every other choice too. The keypad
  /// cannot be read back, and a key was once found holding another page's action.
  var writable: [Slot] {
    pending + Slot.all.filter { slot in
      guard let action = self[slot.page, slot.control]?.action, !action.isIncomplete else { return false }
      return !isPending(slot.page, slot.control)
    }
  }

  /// Controls that changed since they were stored.
  var pending: [Slot] {
    Slot.all.filter { isPending($0.page, $0.control) }
  }

  /// Exchanges two controls. One that was never set has nothing to give: the
  /// other then goes quiet if the keypad holds its action, instead of doubling it.
  mutating func swap(_ page: Int, _ first: ControlID, _ second: ControlID) {
    func moved(_ binding: KeyBinding?, leaving slot: Slot) -> KeyBinding? {
      binding ?? (stored(slot) == nil ? nil : KeyBinding(action: .off))
    }
    let (one, two) = (self[page, first], self[page, second])
    self[page, first] = moved(two, leaving: Slot(page: page, control: first))
    self[page, second] = moved(one, leaving: Slot(page: page, control: second))
  }

  /// Takes back what these controls did in an earlier map. What the keypad
  /// holds stays as it is, and so does everything chosen for other controls.
  mutating func restore(_ slots: [Slot], from earlier: DeckConfig) {
    for slot in slots { self[slot.page, slot.control] = earlier[slot.page, slot.control] }
  }

  func changedSlots(from other: DeckConfig) -> [Slot] {
    Slot.all.filter { self[$0.page, $0.control] != other[$0.page, $0.control] }
  }

  /// Every control of the pages sends nothing, also those this app never wrote.
  mutating func clear(pages: Range<Int>) {
    for slot in Slot.all where pages.contains(slot.page) { self[slot.page, slot.control] = KeyBinding(action: .off) }
  }

  mutating func fill(page: Int, with preset: DeckPreset) {
    for (control, binding) in preset.bindings { self[page, control] = binding }
  }

  /// For the widget gallery and the README's pictures.
  static var example: DeckConfig {
    var config = DeckConfig()
    config.fill(page: 0, with: .basic)
    return config
  }
}

/// The page the widget shows. The keypad does not tell which page it is on.
struct WidgetPage: Codable, Equatable { var page = 0 }
