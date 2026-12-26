import Foundation

/// JSON files in the App Group container, the one place both the app and the
/// sandboxed widget can reach (same approach as Roadie).
struct SharedStore {
  static let mapFile = "keymap.json"
  static let widgetPageFile = "widget-page.json"

  let directory: URL

  /// The picture of an app, drawn by the app for the sandboxed widget.
  func iconFile(for path: String) -> URL {
    directory.appendingPathComponent("icon-" + path.replacingOccurrences(of: "/", with: "_") + ".png")
  }

  init?(bundle: Bundle = .main) {
    guard let group = bundle.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String, !group.isEmpty,
      let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
    else { return nil }
    directory = container.appendingPathComponent("Deck", isDirectory: true)
  }

  init(directory: URL) { self.directory = directory }

  func write<Value: Encodable>(_ value: Value, as name: String) throws {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    try JSONEncoder().encode(value).write(to: directory.appendingPathComponent(name), options: .atomic)
  }

  func read<Value: Decodable>(_ type: Value.Type, from name: String) -> Value? {
    guard let data = try? Data(contentsOf: directory.appendingPathComponent(name)) else { return nil }
    return try? JSONDecoder().decode(type, from: data)
  }
}
