import AppKit
import SwiftUI

/// The palette’s text field. It’s AppKit’s so that it can take the keyboard from the episodes as
/// soon as it appears, and so that ↑, ↓, Return and Esc reach the palette.
struct PaletteField: NSViewRepresentable {
  @Binding var text: String
  var prompt: String
  var onMove: (Int) -> Void
  var onSubmit: () -> Void
  var onCancel: () -> Void

  func makeNSView(context: Context) -> FocusingTextField {
    let field = FocusingTextField()
    field.isBordered = false
    field.drawsBackground = false
    field.focusRingType = .none
    field.font = .preferredFont(forTextStyle: .title3)
    field.placeholderString = prompt
    field.delegate = context.coordinator
    field.cell?.isScrollable = true
    field.cell?.wraps = false
    field.setAccessibilityLabel(String(localized: "Jump to"))
    field.setAccessibilityHelp(
      String(
        localized:
          "Use the Up Arrow and Down Arrow keys to choose an item, then press Return to open it."
      )
    )
    return field
  }

  func updateNSView(_ field: FocusingTextField, context: Context) {
    context.coordinator.parent = self
    if field.stringValue != text { field.stringValue = text }
  }

  func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

  final class Coordinator: NSObject, NSTextFieldDelegate {
    var parent: PaletteField

    init(parent: PaletteField) { self.parent = parent }

    func controlTextDidChange(_ notification: Notification) {
      guard let field = notification.object as? NSTextField else { return }
      parent.text = field.stringValue
    }

    func control(
      _ control: NSControl,
      textView: NSTextView,
      doCommandBy selector: Selector
    ) -> Bool {
      switch selector {
      case #selector(NSResponder.moveUp(_:)): parent.onMove(-1)
      case #selector(NSResponder.moveDown(_:)): parent.onMove(1)
      case #selector(NSResponder.insertNewline(_:)): parent.onSubmit()
      case #selector(NSResponder.cancelOperation(_:)): parent.onCancel()
      default: return false
      }
      return true
    }
  }
}

/// Takes the keyboard as soon as it appears.
final class FocusingTextField: NSTextField {
  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    window?.makeFirstResponder(self)
    // Again once SwiftUI has finished adding it, in case that took the keyboard back.
    Task { @MainActor [weak self] in
      guard let self, let window, currentEditor() == nil else { return }
      window.makeFirstResponder(self)
    }
  }
}
