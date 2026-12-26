import Foundation

/// A page to start from, after what people commonly put on a Stream Deck.
struct DeckPreset: Identifiable {
  let name: String
  /// What the page needs, shown before it replaces anything.
  let note: String
  let bindings: [ControlID: KeyBinding]

  var id: String { name }

  /// In `ControlID` order: knob 1, knob 2, then the keys row by row.
  private init(_ name: String, _ note: String, _ list: [KeyBinding]) {
    precondition(list.count == ControlID.allCases.count, name)
    self.name = name
    self.note = note
    bindings = Dictionary(uniqueKeysWithValues: zip(ControlID.allCases, list))
  }

  private static func key(_ title: String, _ symbol: String, _ stroke: String) -> KeyBinding {
    KeyBinding(title: title, symbol: symbol, action: .keys([KeyStroke(stroke)!]))
  }

  private static func system(_ title: String, _ symbol: String, _ shortcut: SystemShortcut) -> KeyBinding {
    KeyBinding(title: title, symbol: symbol, action: .keys([shortcut.stroke]))
  }

  private static func app(_ path: String, _ title: String = "") -> KeyBinding {
    KeyBinding(title: title, action: .mac([MacStep(kind: .app, value: path)]))
  }

  private static func site(_ title: String, _ symbol: String, _ address: String) -> KeyBinding {
    KeyBinding(title: title, symbol: symbol, action: .mac([MacStep(kind: .url, value: address)]))
  }

  private static func text(_ title: String, _ symbol: String, _ text: String) -> KeyBinding {
    KeyBinding(title: title, symbol: symbol, action: .mac([MacStep(kind: .text, value: text)]))
  }

  private static func timer(_ minutes: Int) -> KeyBinding {
    KeyBinding(action: .mac([MacStep(kind: .timer, value: "\(minutes)")]))
  }

  private static let volume = [MediaKey.volumeDown, .mute, .volumeUp].map { KeyBinding(action: .media($0)) }
  /// These work in Safari, Chrome, VS Code and Xcode alike.
  private static let tabs = (previous: key("이전 탭", "chevron.left.square", "⇧⌘["), next: key("다음 탭", "chevron.right.square", "⇧⌘]"))

  static var basic: DeckPreset {
    DeckPreset("기본", "", volume + [
      // Video players skip a few seconds for each step of the knob.
      key("되감기", "gobackward", "←"), KeyBinding(action: .media(.playPause)), key("빨리감기", "goforward", "→"),
      key("복사", "doc.on.doc", "⌘C"), key("붙여넣기", "clipboard", "⌘V"), system("캡처", "camera.viewfinder", .captureArea),
      app("/Applications/Safari.app"), app("/System/Library/CoreServices/Finder.app"), app("/System/Applications/Notes.app", "메모"),
      system("검색", "magnifyingglass", .search), system("모든 윈도우", "macwindow.on.rectangle", .windows), key("화면 잠금", "lock.fill", "⌃⌘Q"),
    ])
  }

  static var all: [DeckPreset] {
    [
      basic,
      DeckPreset("맥 조작", "아래 노브로 데스크탑을 넘깁니다.", volume + [
        system("이전 데스크탑", "arrow.left.square", .spaceLeft), system("모든 윈도우", "macwindow.on.rectangle", .windows),
        system("다음 데스크탑", "arrow.right.square", .spaceRight),
        system("캡처 도구", "camera.viewfinder", .captureTool), key("이모지", "face.smiling", "⌃⌘Space"), key("화면 잠금", "lock.fill", "⌃⌘Q"),
        key("전체 화면", "arrow.up.left.and.arrow.down.right", "⌃⌘F"), key("최소화", "minus.square", "⌘M"), key("앱 가리기", "eye.slash", "⌘H"),
        key("강제 종료", "exclamationmark.octagon", "⌥⌘⎋"), key("설정", "gearshape", "⌘,"),
        app("/System/Applications/System Settings.app", "시스템 설정"),
      ]),
      DeckPreset("집중과 문구", "타이머는 같은 키를 다시 누르면 취소됩니다. 문구는 복사되니 원하는 곳에 붙여넣으세요.", volume + [
        key("실행 취소", "arrow.uturn.backward", "⌘Z"), key("붙여넣기", "clipboard", "⌘V"), key("다시 실행", "arrow.uturn.forward", "⇧⌘Z"),
        timer(5), timer(25), timer(50),
        text("확인", "checkmark.circle", "확인했습니다. 감사합니다."), text("알겠습니다", "hand.thumbsup", "네, 알겠습니다."), text("나중에", "arrowshape.turn.up.left", "확인하고 다시 연락드리겠습니다."),
        app("/System/Applications/Notes.app", "메모"), app("/System/Applications/Calendar.app", "캘린더"), key("화면 잠금", "lock.fill", "⌃⌘Q"),
      ]),
      DeckPreset("웹 서핑", "Safari나 Chrome이 맨 앞에 있을 때 동작합니다. 아래 노브로 탭을 넘깁니다.", volume + [
        tabs.previous, key("새 탭", "plus.square", "⌘T"), tabs.next,
        key("뒤로", "chevron.left", "⌘["), key("앞으로", "chevron.right", "⌘]"), key("새로 고침", "arrow.clockwise", "⌘R"),
        key("탭 닫기", "xmark.square", "⌘W"), key("닫은 탭 열기", "arrow.uturn.backward.square", "⇧⌘T"), key("주소창", "character.cursor.ibeam", "⌘L"),
        key("찾기", "magnifyingglass", "⌘F"), key("크게", "plus.magnifyingglass", "⌘="), key("작게", "minus.magnifyingglass", "⌘-"),
      ]),
      DeckPreset("회의 (Google Meet)", "회의 탭이 맨 앞에 있을 때 동작합니다.", volume + [
        tabs.previous, key("새 탭", "plus.square", "⌘T"), tabs.next,
        key("마이크", "mic.fill", "⌘D"), key("카메라", "video.fill", "⌘E"), key("손들기", "hand.raised.fill", "⌃⌘H"),
        key("채팅", "bubble.left.fill", "⌃⌘C"), key("참가자", "person.2.fill", "⌃⌘P"), system("캡처", "camera.viewfinder", .captureArea),
        site("Meet", "video.badge.plus", "meet.google.com"), site("캘린더", "calendar", "calendar.google.com"),
        key("나가기", "phone.down.fill", "⌘W"),
      ]),
      DeckPreset("회의 (Zoom)", "Zoom 회의 창이 맨 앞에 있을 때 동작합니다.", volume + [
        key("이전 사람들", "chevron.left", "⌃P"), key("보기 전환", "rectangle.grid.2x2", "⇧⌘W"), key("다음 사람들", "chevron.right", "⌃N"),
        key("마이크", "mic.fill", "⇧⌘A"), key("카메라", "video.fill", "⇧⌘V"), key("손들기", "hand.raised.fill", "⌥Y"),
        key("화면 공유", "rectangle.on.rectangle", "⇧⌘S"), key("채팅", "bubble.left.fill", "⇧⌘H"), key("참가자", "person.2.fill", "⌘U"),
        key("녹화", "record.circle", "⇧⌘R"), system("캡처", "camera.viewfinder", .captureArea), key("나가기", "phone.down.fill", "⌘W"),
      ]),
      DeckPreset("개발 (VS Code)", "VS Code가 맨 앞에 있을 때 동작합니다. 아래 노브로 탭을 넘깁니다.", volume + [
        tabs.previous, key("파일 열기", "doc.text.magnifyingglass", "⌘P"), tabs.next,
        key("명령", "command", "⇧⌘P"), key("터미널", "terminal", "⌃`"), key("전체 검색", "magnifyingglass", "⇧⌘F"),
        key("주석", "text.bubble", "⌘/"), key("코드 정리", "text.alignleft", "⇧⌥F"), key("빠른 수정", "lightbulb", "⌘."),
        key("사이드바", "sidebar.left", "⌘B"), key("실행 취소", "arrow.uturn.backward", "⌘Z"), site("GitHub", "chevron.left.forwardslash.chevron.right", "github.com"),
      ]),
      DeckPreset("영상 편집", "Final Cut Pro 기준입니다. 위 노브는 한 프레임씩, 아래 노브는 타임라인 확대입니다.", [
        key("이전 프레임", "backward.frame.fill", "←"), key("재생", "playpause.fill", "Space"), key("다음 프레임", "forward.frame.fill", "→"),
        key("축소", "minus.magnifyingglass", "⌘-"), key("전체 보기", "arrow.left.and.right", "⇧Z"), key("확대", "plus.magnifyingglass", "⌘="),
        key("거꾸로 재생", "backward.fill", "J"), key("멈춤", "pause.fill", "K"), key("재생", "play.fill", "L"),
        key("시작점", "arrow.right.to.line", "I"), key("끝점", "arrow.left.to.line", "O"), key("자르기", "scissors", "⌘B"),
        key("실행 취소", "arrow.uturn.backward", "⌘Z"), key("다시 실행", "arrow.uturn.forward", "⇧⌘Z"), key("마커", "bookmark.fill", "M"),
      ]),
    ]
  }
}
