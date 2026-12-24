import SwiftUI

extension Animation {
  /// For a change in place, such as a count or a symbol. With Reduce Motion it’s a plain fade.
  static func change(reducingMotion: Bool) -> Animation {
    reducingMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.3)
  }
}

extension AnyTransition {
  /// For something that comes and goes, making room for itself rather than pushing in.
  static func appearing(reducingMotion: Bool) -> AnyTransition {
    reducingMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.9))
  }
}

/// Fades content in once it’s been needed long enough to notice, so a quick load doesn’t flash.
struct DelayedAppearance: ViewModifier {
  @State private var isShowing = false

  func body(content: Content) -> some View {
    content
      .opacity(isShowing ? 1 : 0)
      .task {
        guard (try? await Task.sleep(for: .milliseconds(250))) != nil else { return }
        withAnimation(.easeIn(duration: 0.2)) { isShowing = true }
      }
  }
}

extension View {
  /// Bounces the view’s symbol once just after it appears, to draw the eye to a result. Nothing
  /// moves with Reduce Motion.
  func bounceOnAppear() -> some View {
    modifier(BounceOnAppear())
  }
}

private struct BounceOnAppear: ViewModifier {
  @State private var bounces = 0
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func body(content: Content) -> some View {
    content
      .symbolEffect(.bounce, value: bounces)
      .task {
        // After the first frame, or there’d be no change to play the effect for.
        guard !reduceMotion, (try? await Task.sleep(for: .milliseconds(150))) != nil else { return }
        bounces += 1
      }
  }
}
