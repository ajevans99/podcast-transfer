import Dependencies
import Foundation
import OSLog
import Observation
import PodcastTransferCore
import PodcastTransferTelemetry
import Sharing

/// The Podcasts library, the destination, and the transfer between them. The app has one, which
/// its windows share.
@Observable
@MainActor
public final class PodcastTransferViewModel {
  @ObservationIgnored private let logger = Logger(
    subsystem: "PodcastTransfer",
    category: "ViewModel"
  )

  @ObservationIgnored @Dependency(\.podcastLibrary) private var podcastLibrary
  @ObservationIgnored @Dependency(\.libraryAccess) private var libraryAccess
  @ObservationIgnored @Dependency(\.transferClient) private var transferClient
  @ObservationIgnored @Dependency(\.destinationClient) private var destinationClient
  @ObservationIgnored @Dependency(\.volumeClient) private var volumeClient
  @ObservationIgnored @Dependency(\.telemetryClient) private var telemetryClient
  @ObservationIgnored @Dependency(\.feedbackClient) private var feedbackClient

  @ObservationIgnored
  @Shared(.podcastDestination) private var persistedDestination: URL? = nil

  /// The episodes downloaded in Apple Podcasts, newest first.
  public private(set) var episodes: [PodcastEpisode] = []
  /// The shows those episodes are from, by name.
  public private(set) var shows: [Show] = []
  public private(set) var isLoading = false
  /// Why the library couldn’t be read, the last time it was.
  public private(set) var libraryError: String?
  private var hasLoaded = false
  private var isAccessGranted = true

  public private(set) var destinationStatus = DestinationStatus.loading
  /// The episodes at the destination, newest first.
  public private(set) var destinationEpisodes: [PodcastEpisode] = []
  /// The disk to eject when the destination’s is no longer needed, or `nil` if it can’t be ejected.
  public private(set) var ejectableVolume: URL?
  public private(set) var isEjecting = false
  private var transferredEpisodeIDs: Set<PodcastEpisode.ID> = []
  private var destinationLoads = 0

  public private(set) var transferState = TransferState.idle

  public init() {}

  /// Loads everything, then keeps up with disks being connected and disconnected until it’s
  /// cancelled. A window that opens later loads again, because nothing keeps up without a window.
  public func task() async {
    // From before loading, so a disk that comes or goes in the meantime isn’t missed.
    let diskChanges = volumeClient.changes()
    isAccessGranted = libraryAccess.isGranted()
    await load()
    for await _ in diskChanges {
      await loadDestination()
    }
  }

  /// Reads the library and the destination again, and puts away the last transfer’s result.
  public func refresh() async {
    if !isTransferring { transferState = .idle }
    await load()
  }

  private func load() async {
    await loadLibrary()
    await loadDestination()
  }

  // MARK: Library

  public var libraryStatus: LibraryStatus {
    if !episodes.isEmpty { return .loaded }
    if !isAccessGranted { return .needsAccess }
    if let libraryError { return .failed(libraryError) }
    return hasLoaded ? .empty : .loading
  }

  /// The folder to grant access to: the Apple Podcasts group container.
  public var librarySuggestedFolder: URL {
    PodcastLibraryPaths.applePodcastsGroupContainer()
  }

  /// Remembers access to the Podcasts library, then reads it.
  public func grantLibraryAccess(_ folder: URL) async throws {
    do {
      try libraryAccess.grant(folder)
    } catch {
      logger.error("Could not save library access: \(error.localizedDescription, privacy: .public)")
      throw error
    }
    isAccessGranted = true
    await refresh()
  }

  private func loadLibrary() async {
    isLoading = true
    defer { isLoading = false }
    do {
      let found = try await podcastLibrary.loadEpisodes()
      // Reading can work without access being granted here, such as with Full Disk Access.
      if found != nil { isAccessGranted = true }
      episodes = found ?? []
      shows = Show.all(in: episodes)
      libraryError = nil
    } catch {
      libraryError = error.localizedDescription
      logger.error("Could not read the library: \(error.localizedDescription, privacy: .public)")
    }
    hasLoaded = true
  }

  // MARK: Destination

  public var destination: Destination? { persistedDestination.map(Destination.init) }

  /// Remembers where to copy episodes to, then reads what’s there.
  public func setDestination(_ url: URL) async throws {
    try changeDestination(to: url)
    await loadDestination()
  }

  /// Remembers where to copy episodes to, and forgets what was known about the old destination. If
  /// that stayed until the new one was read, deleting or ejecting would affect the old one.
  func changeDestination(to url: URL) throws {
    let destination = Destination(url)
    guard !destination.isInPodcastsLibrary else {
      throw DestinationInPodcastsLibrary(destination: destination)
    }
    $persistedDestination.withLock { $0 = url }
    if !isTransferring { transferState = .idle }
    destinationLoads += 1
    destinationStatus = .loading
    destinationEpisodes = []
    transferredEpisodeIDs = []
    ejectableVolume = nil
  }

  /// Permanently deletes files from the destination. If some can’t be deleted, deletes the rest and
  /// then throws the first error.
  public func delete(_ episodes: [PodcastEpisode]) async throws {
    guard let destination else { return }
    var firstError: (any Error)?
    for episode in episodes {
      do {
        try destination.checkDeletion(of: episode.fileURL)
        try await destinationClient.deleteEpisode(episode.fileURL)
      } catch {
        firstError = firstError ?? error
      }
    }
    await loadDestination()
    if let firstError { throw firstError }
  }

  public func eject() async throws {
    guard let ejectableVolume, !isEjecting, !isTransferring else { return }
    isEjecting = true
    defer { isEjecting = false }
    try await volumeClient.eject(ejectableVolume)
    await loadDestination()
  }

  func loadDestination() async {
    destinationLoads += 1
    let load = destinationLoads
    var status = DestinationStatus.notChosen
    var found: [PodcastEpisode] = []
    var transferred: [PodcastEpisode.ID: URL] = [:]
    var volume: URL?

    if let url = persistedDestination {
      if await volumeClient.isConnected(url) {
        volume = await volumeClient.ejectableVolume(url)
        do {
          found = try await destinationClient.listEpisodes(url)
          transferred = await destinationClient.transferredFiles(episodes, url)
          status = .ready
        } catch {
          status = .failed(error.localizedDescription)
        }
      } else {
        status = .disconnected
      }
    }

    // A newer load, such as one for a disk that was just ejected, knows better.
    guard load == destinationLoads else { return }
    destinationStatus = status
    destinationEpisodes = described(found.newestFirst(), transferred: transferred)
    transferredEpisodeIDs = Set(transferred.keys)
    ejectableVolume = volume
  }

  /// Fills in what the library knows about files at the destination. A file says little about its
  /// episode, and its name can’t have every character that a title can.
  private func described(
    _ files: [PodcastEpisode],
    transferred: [PodcastEpisode.ID: URL]
  ) -> [PodcastEpisode] {
    // Only the show’s folder and the file, because the path to them can be written in several ways.
    func key(_ url: URL) -> [String] { Array(url.pathComponents.suffix(2)) }
    let known = Dictionary(
      episodes.compactMap { episode in transferred[episode.id].map { (key($0), episode) } },
      uniquingKeysWith: { first, _ in first }
    )
    let artwork = Dictionary(uniqueKeysWithValues: shows.map { ($0.id, $0.artworkURL) })
    return files.map { file in
      guard var episode = known[key(file.fileURL)] else {
        var file = file
        file.podcastArtworkURL = artwork[file.podcastTitle] ?? nil
        return file
      }
      episode.fileURL = file.fileURL
      episode.fileSize = file.fileSize
      episode.createdAt = file.createdAt
      return episode
    }
  }

  // MARK: Transfer

  public var isTransferring: Bool {
    if case .inProgress = transferState { return true }
    return false
  }

  public func transfer(_ episodes: [PodcastEpisode]) async {
    guard !isTransferring else { return }
    guard let destination = persistedDestination else {
      telemetryClient.track(
        .transferFailed(reason: .noDestination, selectedCount: episodes.count)
      )
      transferState = .failed(String(localized: "Choose a destination first."))
      return
    }
    guard !episodes.isEmpty else {
      telemetryClient.track(.transferFailed(reason: .noSelection, selectedCount: 0))
      transferState = .failed(String(localized: "Select at least one episode to transfer."))
      return
    }

    telemetryClient.track(.transferStarted(selectedCount: episodes.count))
    var progress = TransferProgress(episodes: episodes)
    transferState = .inProgress(progress)
    do {
      for try await event in transferClient.transfer(episodes, destination) {
        progress.apply(event)
        transferState = .inProgress(progress)
      }
      let outcome = progress.outcome(destination: destination)
      transferState = .finished(outcome)
      telemetryClient.track(
        .transferCompleted(
          copied: outcome.copied,
          skipped: outcome.skipped,
          failed: outcome.failed.count
        )
      )
      feedbackClient.transferEnded(outcome.text, outcome.copied > 0)
    } catch {
      transferState = .failed(error.localizedDescription)
      telemetryClient.track(
        .transferFailed(reason: .transferError, selectedCount: episodes.count)
      )
      feedbackClient.transferEnded(error.localizedDescription, false)
    }
    await loadDestination()
  }

  /// Where a downloaded episode is in a transfer, or whether it’s at the destination.
  public func status(of episode: PodcastEpisode) -> EpisodeStatus? {
    switch transferState {
    case .inProgress(let progress) where progress.episodes.contains { $0.id == episode.id }:
      switch progress.results[episode.id] {
      case .copied, .skipped: return .transferred
      case .failed(let reason): return .failed(reason)
      case nil:
        return progress.current?.id == episode.id
          ? .copying(progress.currentFraction) : .waiting
      }
    case .finished(let outcome):
      if let failure = outcome.failed.first(where: { $0.source == episode.fileURL }) {
        return .failed(failure.reason)
      }
    case .idle, .inProgress, .failed: break
    }
    return transferredEpisodeIDs.contains(episode.id) ? .transferred : nil
  }
}

/// Whether there are episodes to show, and if not, why not.
public enum LibraryStatus: Equatable, Sendable {
  case loading
  case needsAccess
  case failed(String)
  case empty
  case loaded
}

public enum DestinationStatus: Equatable, Sendable {
  case loading
  case notChosen
  /// The disk it’s on isn’t connected.
  case disconnected
  case failed(String)
  case ready
}

/// Where an episode is in a transfer, or that it’s at the destination.
public enum EpisodeStatus: Equatable, Sendable {
  case waiting
  /// How much is copied, from 0 to 1.
  case copying(Double)
  case transferred
  case failed(String)
}

/// A show with downloaded episodes.
public struct Show: Identifiable, Equatable, Sendable {
  public var title: String
  public var author: String?
  public var artworkURL: URL?
  public var episodeCount: Int

  public var id: String { title }

  static func all(in episodes: [PodcastEpisode]) -> [Show] {
    Dictionary(grouping: episodes, by: \.podcastTitle)
      .map { title, episodes in
        Show(
          title: title,
          author: episodes.lazy.compactMap(\.author).first,
          artworkURL: episodes.lazy.compactMap { $0.podcastArtworkURL ?? $0.artworkURL }.first,
          episodeCount: episodes.count
        )
      }
      .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
  }
}
