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
    if let index = Self.keys.firstIndex(of: self) { return "키 \(index + 1)" }
    let knob = Self.knobs[0].contains(self) ? "노브 1" : "노브 2"
    switch self {
    case .knob1Left, .knob2Left: return "\(knob) 왼쪽으로"
    case .knob1Right, .knob2Right: return "\(knob) 오른쪽으로"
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
    case .mac(let steps): return steps.count == 1 ? steps[0].kind.symbol : "square.stack.3d.up.fill"
    }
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
  /// Set when the app's own icon is shown instead of a symbol.
  var iconPath: String? { symbol.isEmpty ? action.iconPath : nil }
}

/// The key map as chosen here, and what of it the keypad already holds.
///
/// The keypad cannot be read back. A control without a binding is one this app
/// never touched: it keeps whatever the keypad came with.
struct DeckConfig: Codable, Equatable {
  static let pageCount = 3

  struct Slot: Hashable {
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

  init() {}

  subscript(_ page: Int, _ control: ControlID) -> KeyBinding? {
    get { bindings[page][control.rawValue] }
    set { bindings[page][control.rawValue] = newValue }
  }

  /// What was last stored on the keypad, nil when this app never wrote it.
  func stored(_ slot: Slot) -> KeypadAction? { written[slot.page][slot.control.rawValue] }

  mutating func markStored(_ slot: Slot, _ action: KeypadAction?) {
    written[slot.page][slot.control.rawValue] = action.map(slot.held)
  }

  /// The controls the Mac acts on, with what it does.
  var macSteps: [Slot: [MacStep]] {
    var found: [Slot: [MacStep]] = [:]
    for slot in Slot.all { if case .mac(let steps) = self[slot.page, slot.control]?.action { found[slot] = steps } }
    return found
  }

  func isPending(_ page: Int, _ control: ControlID) -> Bool {
    guard let action = self[page, control]?.action else { return false }
    let slot = Slot(page: page, control: control)
    return slot.held(action) != stored(slot)
  }

  /// Everything the next save has to write.
  var pending: [Slot] {
    Slot.all.filter { isPending($0.page, $0.control) }
  }

  /// Nothing on the page does anything.
  func isEmpty(page: Int) -> Bool { bindings[page].values.allSatisfy { $0.action == .off } }

  /// Every control of the pages sends nothing, also those this app never wrote.
  mutating func clear(pages: Range<Int>) {
    for slot in Slot.all where pages.contains(slot.page) { self[slot.page, slot.control] = KeyBinding(action: .off) }
  }

  mutating func fillWithSuggestion(page: Int) { bindings[page] = Self.suggested.bindings[0] }

  /// A first page to start from; also the widget gallery and the README's pictures.
  static let suggested: DeckConfig = {
    var config = DeckConfig()
    func set(_ control: ControlID, _ action: KeypadAction, _ title: String = "", _ symbol: String = "") {
      config[0, control] = KeyBinding(title: title, symbol: symbol, action: action)
    }
    func stroke(_ modifiers: UInt8, _ key: String) -> KeypadAction {
      .keys([KeyStroke(modifiers: modifiers, usage: KeyStroke.keys.first { $0.name == key }!.usage)])
    }
    set(.knob1Left, .media(.volumeDown))
    set(.knob1Press, .media(.mute))
    set(.knob1Right, .media(.volumeUp))
    // Arrow keys: video players skip a few seconds for each step of the knob.
    set(.knob2Left, stroke(0, "←"), "되감기", "gobackward")
    set(.knob2Press, .media(.playPause))
    set(.knob2Right, stroke(0, "→"), "빨리감기", "goforward")
    set(.key1, stroke(KeyStroke.command, "C"), "복사", "doc.on.doc")
    set(.key2, stroke(KeyStroke.command, "V"), "붙여넣기", "clipboard")
    set(.key3, stroke(KeyStroke.shift | KeyStroke.command, "4"), "캡처", "camera.viewfinder")
    set(.key4, .mac([MacStep(kind: .app, value: "/Applications/Safari.app")]))
    set(.key5, .mac([MacStep(kind: .app, value: "/System/Library/CoreServices/Finder.app")]))
    set(.key6, .mac([MacStep(kind: .app, value: "/System/Applications/Notes.app")]), "메모")
    set(.key7, stroke(KeyStroke.command, "Space"), "검색", "magnifyingglass")
    set(.key8, stroke(KeyStroke.control, "↑"), "모든 윈도우", "macwindow.on.rectangle")
    set(.key9, stroke(KeyStroke.control | KeyStroke.command, "Q"), "화면 잠금", "lock.fill")
    return config
  }()
}

/// The page the widget shows. The keypad does not tell which page it is on.
struct WidgetPage: Codable, Equatable { var page = 0 }
