// swift-tools-version:6.0
import PackageDescription

// Builds everything but the app's entry points without the Xcode project, so
// `make swift-test` and the tools run from the terminal. The sources are
// symlinks: a package rooted at `app/macos/` would sweep in the asset catalog.
let package = Package(
  name: "StreamDeckCore",
  platforms: [.macOS(.v14)],
  targets: [
    .target(name: "StreamDeckCore", path: "Sources/StreamDeckCore"),
    .testTarget(name: "StreamDeckCoreTests", dependencies: ["StreamDeckCore"], path: "Tests"),
    // Draws the app icon into the asset catalog (`make app-icon`).
    .executableTarget(name: "streamdeck-icon", path: "Icon"),
    // Renders the widget's and the window's own views into docs/ (`make snapshots`).
    .executableTarget(
      name: "streamdeck-snapshots",
      path: "Snapshots",
      exclude: ["Widget/DeckWidgetBundle.swift", "Widget/Info.plist", "Widget/StreamDeckWidget.entitlements"]
    ),
  ],
  swiftLanguageModes: [.v5]
)
