import AppIntents

/// Shows another page of the key map in the widget.
struct PageIntent: AppIntent {
  static let title: LocalizedStringResource = "스트림덱 페이지 보기"
  static let isDiscoverable = false

  @Parameter(title: "Page") var page: Int

  init() {}
  init(_ page: Int) { self.page = page }

  func perform() async throws -> some IntentResult {
    guard (0..<DeckConfig.pageCount).contains(page) else { return .result() }
    try SharedStore()?.write(WidgetPage(page: page), as: SharedStore.widgetPageFile)
    return .result()
  }
}
