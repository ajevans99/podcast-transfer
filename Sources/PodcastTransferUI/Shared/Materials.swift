import AppKit
import SwiftUI

extension View {
  /// Liquid Glass behind a floating panel, or a material before macOS 26.
  @ViewBuilder func panelGlass(in shape: some InsettableShape) -> some View {
    if #available(macOS 26, *) {
      glassEffect(.regular, in: shape)
    } else {
      background(.regularMaterial, in: shape)
        .overlay { shape.strokeBorder(.separator) }
    }
  }

  /// Shows the content’s background behind the toolbar. Without a list to scroll under it, the
  /// toolbar has a background of its own, which looks gray beside the content in dark mode.
  @ViewBuilder func clearToolbarBackground(_ isClear: Bool = true) -> some View {
    if #available(macOS 15, *) {
      toolbarBackgroundVisibility(isClear ? .hidden : .automatic, for: .windowToolbar)
    } else {
      toolbarBackground(isClear ? .hidden : .automatic, for: .windowToolbar)
    }
  }

  /// The window’s main action: tinted glass, or a filled button before macOS 26.
  @ViewBuilder func prominentButtonStyle() -> some View {
    if #available(macOS 26, *) {
      buttonStyle(.glassProminent)
    } else {
      buttonStyle(.borderedProminent)
    }
  }
}

/// The background of the episodes. In dark mode macOS tints it with the desktop picture, as it
/// does the sidebar and toolbar, so nothing in the window looks gray beside the rest.
struct ContentBackground: NSViewRepresentable {
  func makeNSView(context: Context) -> NSVisualEffectView {
    let view = NSVisualEffectView()
    view.material = .contentBackground
    view.blendingMode = .behindWindow
    return view
  }

  func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
