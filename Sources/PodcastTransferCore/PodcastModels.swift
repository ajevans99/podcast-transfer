import Foundation

public struct PodcastEpisode: Codable, Identifiable, Hashable, Sendable {
  public var id: String { fileURL.path }
  public var title: String
  public var podcastTitle: String
  public var author: String?
  public var duration: TimeInterval?
  public var artworkURL: URL?
  /// The show’s artwork, which can differ from the episode’s.
  public var podcastArtworkURL: URL?
  public var fileURL: URL
  public var fileSize: Int64
  public var createdAt: Date?

  public init(
    title: String,
    podcastTitle: String,
    author: String? = nil,
    duration: TimeInterval? = nil,
    fileURL: URL,
    fileSize: Int64,
    createdAt: Date?,
    artworkURL: URL? = nil,
    podcastArtworkURL: URL? = nil
  ) {
    self.title = title
    self.podcastTitle = podcastTitle
    self.author = author
    self.duration = duration
    self.artworkURL = artworkURL
    self.podcastArtworkURL = podcastArtworkURL
    self.fileURL = fileURL
    self.fileSize = fileSize
    self.createdAt = createdAt
  }
}

public struct EpisodeMetadata: Sendable, Equatable {
  public var title: String?
  public var podcastTitle: String?
  public var author: String?
  public var duration: TimeInterval?
  public var artworkURL: URL?

  public init(
    title: String? = nil,
    podcastTitle: String? = nil,
    author: String? = nil,
    duration: TimeInterval? = nil,
    artworkURL: URL? = nil
  ) {
    self.title = title
    self.podcastTitle = podcastTitle
    self.author = author
    self.duration = duration
    self.artworkURL = artworkURL
  }
}

public struct TransferOutcome: Sendable, Equatable {
  public var destination: URL
  public var copied: Int
  public var skipped: Int
  public var failed: [TransferFailure]

  public init(destination: URL, copied: Int, skipped: Int, failed: [TransferFailure]) {
    self.destination = destination
    self.copied = copied
    self.skipped = skipped
    self.failed = failed
  }
}

public struct TransferFailure: Sendable, Identifiable, Equatable {
  public var id: URL { source }
  public var source: URL
  public var reason: String

  public init(source: URL, reason: String) {
    self.source = source
    self.reason = reason
  }
}

public enum TransferState: Equatable, Sendable {
  case idle
  case inProgress(TransferProgress)
  case finished(TransferOutcome)
  case failed(String)
}

/// How far a transfer has got, and how it went for each episode so far.
public struct TransferProgress: Equatable, Sendable {
  public let episodes: [PodcastEpisode]
  /// The episode being copied.
  public private(set) var current: PodcastEpisode?
  public private(set) var results: [PodcastEpisode.ID: TransferResult] = [:]
  private var writtenBytes: Int64 = 0

  public init(episodes: [PodcastEpisode]) {
    self.episodes = episodes
  }

  public var completed: Int { results.count }
  public var total: Int { episodes.count }

  /// How much of the transfer is done, from 0 to 1. Large episodes count for more than small ones.
  public var fraction: Double {
    let total = episodes.reduce(0) { $0 + Self.weight($1) }
    guard total > 0 else { return 0 }
    let done = episodes.reduce(0) { $0 + (results[$1.id] == nil ? 0 : Self.weight($1)) }
    return (done + (current.map(Self.weight) ?? 0) * currentFraction) / total
  }

  /// How much of ``current`` is copied, from 0 to 1.
  public var currentFraction: Double {
    guard let current, current.fileSize > 0 else { return 0 }
    return min(Double(writtenBytes) / Double(current.fileSize), 1)
  }

  public mutating func apply(_ event: TransferEvent) {
    switch event {
    case .started(let id):
      current = episodes.first { $0.id == id }
      writtenBytes = 0
    case .wrote(let id, let bytes):
      guard current?.id == id else { return }
      writtenBytes = bytes
    case .finished(let id, let result):
      results[id] = result
      current = nil
      writtenBytes = 0
    }
  }

  public func outcome(destination: URL) -> TransferOutcome {
    TransferOutcome(
      destination: destination,
      copied: results.values.count { $0 == .copied },
      skipped: results.values.count { $0 == .skipped },
      failed: episodes.compactMap { episode in
        guard case .failed(let reason) = results[episode.id] else { return nil }
        return TransferFailure(source: episode.fileURL, reason: reason)
      }
    )
  }

  /// Counts an episode of unknown size as one byte, so it still moves the bar.
  private static func weight(_ episode: PodcastEpisode) -> Double {
    Double(max(episode.fileSize, 1))
  }
}

public struct PodcastLibraryPaths {
  /// Root of the Apple Podcasts Group Container. Granting access here covers both the
  /// metadata database (`Documents/`) and the downloaded audio (`Library/Cache/`).
  public static func applePodcastsGroupContainer() -> URL {
    FileManager.default.homeDirectoryForCurrentUser
      .appendingPathComponent(
        "Library/Group Containers/243LU875E5.groups.com.apple.podcasts"
      )
  }

  public static func defaultApplePodcastsDirectory() -> URL {
    FileManager.default.homeDirectoryForCurrentUser
      .appendingPathComponent(
        "Library/Group Containers/243LU875E5.groups.com.apple.podcasts/Library/Cache"
      )
  }

  public static func defaultApplePodcastsDatabase() -> URL {
    FileManager.default.homeDirectoryForCurrentUser
      .appendingPathComponent(
        "Library/Group Containers/243LU875E5.groups.com.apple.podcasts/Documents/MTLibrary.sqlite"
      )
  }
}
