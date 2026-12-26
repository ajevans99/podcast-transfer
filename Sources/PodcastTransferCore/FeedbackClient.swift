import AppKit
import Dependencies

/// Tells people about changes they may not see.
public struct FeedbackClient: Sendable {
  /// Plays a sound when episodes were copied, and has VoiceOver read `message`.
  public var transferEnded: @MainActor @Sendable (_ message: String, _ hasCopied: Bool) -> Void
  /// Has VoiceOver read `message`.
  public var announce: @MainActor @Sendable (_ message: String) -> Void

  public init(
    transferEnded: @escaping @MainActor @Sendable (_ message: String, _ hasCopied: Bool) -> Void,
    announce: @escaping @MainActor @Sendable (_ message: String) -> Void
  ) {
    self.transferEnded = transferEnded
    self.announce = announce
  }
}

extension FeedbackClient {
  public static func live() -> Self {
    let announce: @MainActor @Sendable (String) -> Void = { message in
      NSAccessibility.post(
        element: NSApp.mainWindow ?? NSApp as Any,
        notification: .announcementRequested,
        userInfo: [
          .announcement: message,
          .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ]
      )
    }
    return Self(
      transferEnded: { message, hasCopied in
        if hasCopied { NSSound(named: "Glass")?.play() }
        announce(message)
      },
      announce: announce
    )
  }

  /// Makes no sound.
  public static let preview = Self(transferEnded: { _, _ in }, announce: { _ in })
}

extension FeedbackClient: DependencyKey {
  public static let liveValue: Self = .live()
  public static let previewValue: Self = .preview
  public static let testValue: Self = .preview
}

extension DependencyValues {
  public var feedbackClient: FeedbackClient {
    get { self[FeedbackClient.self] }
    set { self[FeedbackClient.self] = newValue }
  }
}
