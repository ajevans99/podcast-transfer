import Dependencies
import Foundation

/// The permission macOS needs before the app can read the Apple Podcasts library.
public struct LibraryAccessClient: Sendable {
  /// Whether access was granted, now or in an earlier launch.
  public var isGranted: @Sendable () -> Bool
  /// Remembers access to a folder chosen in an open panel.
  public var grant: @Sendable (_ folder: URL) throws -> Void

  public init(
    isGranted: @escaping @Sendable () -> Bool,
    grant: @escaping @Sendable (_ folder: URL) throws -> Void
  ) {
    self.isGranted = isGranted
    self.grant = grant
  }
}

/// Reports that the folder chosen in the open panel doesn’t hold the Podcasts library.
public struct NotPodcastsLibrary: LocalizedError, Equatable {
  public var folder: String

  public var errorDescription: String? {
    String(
      localized:
        "“\(folder)” isn’t the Podcasts library. Try again, and click Grant Access without choosing another folder."
    )
  }
}

extension LibraryAccessClient {
  public static func live(
    library: URL = PodcastLibraryPaths.applePodcastsGroupContainer()
  ) -> Self {
    Self(
      isGranted: { PodcastLibraryAccess.hasBookmark },
      grant: { folder in
        // A folder above the library gives access to it too.
        guard folder.contains(library) else {
          throw NotPodcastsLibrary(folder: folder.lastPathComponent)
        }
        try PodcastLibraryAccess.storeBookmark(for: folder)
      }
    )
  }

  public static let preview = Self(isGranted: { true }, grant: { _ in })
}

extension LibraryAccessClient: DependencyKey {
  public static let liveValue: Self = .live()
  public static let previewValue: Self = .preview
  public static let testValue: Self = .preview
}

extension DependencyValues {
  public var libraryAccess: LibraryAccessClient {
    get { self[LibraryAccessClient.self] }
    set { self[LibraryAccessClient.self] = newValue }
  }
}
