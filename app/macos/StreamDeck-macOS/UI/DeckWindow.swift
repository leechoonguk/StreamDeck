import AppKit

/// Finishes a syllable that is still being composed before a click acts. A
/// click on a page, a key or a button would otherwise take the field away with
/// the last Korean letter in it.
final class DeckWindow: NSWindow {
  override func sendEvent(_ event: NSEvent) {
    if event.type == .leftMouseDown { finishComposing(at: event.locationInWindow) }
    super.sendEvent(event)
  }

  private func finishComposing(at point: NSPoint) {
    guard let text = firstResponder as? NSTextView, text.hasMarkedText(),
      !text.bounds.contains(text.convert(point, from: nil))
    else { return }
    // Typed in as the input method would do it, so the field hears of a change.
    let range = text.markedRange()
    let syllable = (text.string as NSString).substring(with: range)
    text.insertText(syllable, replacementRange: range)
    text.inputContext?.discardMarkedText()
  }
}
