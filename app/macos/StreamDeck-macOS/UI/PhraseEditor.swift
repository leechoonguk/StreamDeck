import AppKit
import SwiftUI

/// Several lines of text without an undo of its own. TextEditor's runs in the
/// window's undo manager next to the key map's, and the two then disagree:
/// the box shows one text and the key copies another.
struct PhraseEditor: NSViewRepresentable {
  @Binding var text: String

  func makeCoordinator() -> Coordinator { Coordinator(self) }

  func makeNSView(context: Context) -> NSScrollView {
    let scroll = NSTextView.scrollableTextView()
    let view = scroll.documentView as! NSTextView
    view.allowsUndo = false
    view.isRichText = false
    view.font = .preferredFont(forTextStyle: .body)
    view.isAutomaticQuoteSubstitutionEnabled = false
    view.isAutomaticDashSubstitutionEnabled = false
    view.textContainerInset = NSSize(width: 0, height: 4)
    view.string = text
    view.textStorage?.delegate = context.coordinator
    view.setAccessibilityLabel("복사할 문구")
    return scroll
  }

  func updateNSView(_ scroll: NSScrollView, context: Context) {
    let coordinator = context.coordinator
    coordinator.parent = self
    // Our own typing coming back: setting it again would break off the composition.
    guard let view = scroll.documentView as? NSTextView, text != coordinator.exchanged else { return }
    coordinator.exchanged = text
    guard view.string != text else { return }
    // Changed from outside, by an undo: the unfinished syllable goes too.
    coordinator.isReplacing = true
    view.inputContext?.discardMarkedText()
    view.unmarkText()
    view.string = text
    coordinator.isReplacing = false
  }

  final class Coordinator: NSObject, NSTextStorageDelegate {
    var parent: PhraseEditor
    var exchanged: String
    var isReplacing = false

    init(_ parent: PhraseEditor) {
      self.parent = parent
      exchanged = parent.text
    }

    /// Hears of a syllable while it is composed. The text view tells only when it
    /// is finished, and the last one would be lost when the editor goes away.
    func textStorage(
      _ storage: NSTextStorage, didProcessEditing mask: NSTextStorageEditActions, range: NSRange, changeInLength: Int
    ) {
      guard !isReplacing, mask.contains(.editedCharacters), storage.string != exchanged else { return }
      exchanged = storage.string
      parent.text = storage.string
    }
  }
}
