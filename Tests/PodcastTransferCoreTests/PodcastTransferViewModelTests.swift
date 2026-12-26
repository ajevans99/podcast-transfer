import Dependencies
import DependenciesTestSupport
import Foundation
import PodcastTransferCore
import PodcastTransferFeature
import PodcastTransferTelemetry
import Testing

@MainActor
@Suite(.dependencies)
struct PodcastTransferViewModelTests {
  private let player = URL(fileURLWithPath: "/Volumes/Player/podcasts")

  @Test
  func loadsEpisodesAndTheirShows() async {
    let episodes: [PodcastEpisode] = [
      .sample("Newest", from: "Night Ferry", daysAgo: 1),
      .sample("Middle", from: "Lane Four", daysAgo: 2),
      .sample("Oldest", from: "Night Ferry", daysAgo: 3),
    ]
    let library = withDependencies {
      $0.podcastLibrary = PodcastLibraryClient { episodes }
    } operation: {
      PodcastTransferViewModel()
    }
    #expect(library.libraryStatus == .loading)

    await library.refresh()

    #expect(library.libraryStatus == .loaded)
    #expect(library.episodes == episodes)
    #expect(library.shows.map(\.title) == ["Lane Four", "Night Ferry"])
    #expect(library.shows.map(\.episodeCount) == [1, 2])
    #expect(library.transferState == .idle)
  }

  @Test
  func saysWhyThereAreNoEpisodes() async {
    let isGranted = LockIsolated(false)
    let result = LockIsolated<Result<[PodcastEpisode], SomeError>>(.failure(SomeError()))
    let library = withDependencies {
      $0.libraryAccess = LibraryAccessClient(
        isGranted: { isGranted.value },
        grant: { _ in isGranted.setValue(true) }
      )
      $0.podcastLibrary = PodcastLibraryClient { try result.value.get() }
    } operation: {
      PodcastTransferViewModel()
    }

    await library.task()
    #expect(library.libraryStatus == .needsAccess)

    try? await library.grantLibraryAccess(library.librarySuggestedFolder)
    #expect(library.libraryStatus == .failed("Something went wrong."))

    result.setValue(.success([]))
    await library.refresh()
    #expect(library.libraryStatus == .empty)
  }

  /// As with Full Disk Access, which doesn’t need access granted here.
  @Test
  func anEmptyLibraryThatCanBeReadDoesNotAskForAccess() async throws {
    let folder = try makeTempDirectory()
    defer { try? FileManager.default.removeItem(at: folder) }
    let noLibrary = PodcastLibraryClient.live(databaseURL: folder.appendingPathComponent("None"))
    let found = try await noLibrary.loadEpisodes()
    let episodes = LockIsolated(found)
    let library = withDependencies {
      $0.libraryAccess.isGranted = { false }
      $0.podcastLibrary = PodcastLibraryClient { episodes.value }
    } operation: {
      PodcastTransferViewModel()
    }

    await library.task()
    #expect(library.libraryStatus == .needsAccess)

    episodes.setValue([])
    await library.refresh()
    #expect(library.libraryStatus == .empty)
  }

  @Test
  func refusesToTransferWithoutADestination() async {
    let telemetry = LockIsolated<[TelemetryEvent]>([])
    let library = withDependencies {
      $0.telemetryClient.track = { event in telemetry.withValue { $0.append(event) } }
    } operation: {
      PodcastTransferViewModel()
    }

    await library.transfer([.sample("Episode")])

    #expect(library.transferState == .failed("Choose a destination first."))
    #expect(telemetry.value == [.transferFailed(reason: .noDestination, selectedCount: 1)])
  }

  @Test
  func transfersEpisodes() async throws {
    let directory = try makeTempDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let destination = directory.appendingPathComponent("destination")
    let episode = PodcastEpisode.sample(
      "Copy Me",
      from: "Testing",
      at: directory.appendingPathComponent("1.mp3")
    )
    try writeTempFile(at: episode.fileURL)
    let telemetry = LockIsolated<[TelemetryEvent]>([])
    let library = withDependencies {
      $0.podcastLibrary = PodcastLibraryClient { [episode] }
      $0.transferClient = .live()
      $0.destinationClient = .live()
      $0.telemetryClient.track = { event in telemetry.withValue { $0.append(event) } }
    } operation: {
      PodcastTransferViewModel()
    }
    await library.refresh()
    try await library.setDestination(destination)
    #expect(library.status(of: episode) == nil)

    await library.transfer([episode])

    #expect(
      library.transferState
        == .finished(TransferOutcome(destination: destination, copied: 1, skipped: 0, failed: []))
    )
    #expect(library.status(of: episode) == .transferred)
    #expect(library.destinationEpisodes.map(\.title) == ["Copy Me"])
    #expect(library.destinationEpisodes.map(\.podcastTitle) == ["Testing"])
    #expect(
      telemetry.value == [
        .transferStarted(selectedCount: 1),
        .transferCompleted(copied: 1, skipped: 0, failed: 0),
      ]
    )
  }

  @Test
  func knowsWhichEpisodesTheDestinationsFilesAre() async throws {
    let directory = try makeTempDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let destination = directory.appendingPathComponent("destination")
    let episode = PodcastEpisode.sample(
      "Part 1/2: Why?",
      at: directory.appendingPathComponent("1.mp3"),
      duration: 60
    )
    try writeTempFile(at: episode.fileURL)
    try writeTempFile(at: destination.appendingPathComponent("Elsewhere/Someone Else’s.mp3"))
    let library = withDependencies {
      $0.podcastLibrary = PodcastLibraryClient { [episode] }
      $0.transferClient = .live()
      $0.destinationClient = .live()
    } operation: {
      PodcastTransferViewModel()
    }
    await library.refresh()
    try await library.setDestination(destination)
    await library.transfer([episode])

    let copy = try #require(library.destinationEpisodes.first { $0.podcastTitle == "Sample Show" })
    #expect(copy.title == "Part 1/2: Why?")
    #expect(copy.duration == 60)
    #expect(copy.fileURL.lastPathComponent == "Part 1-2- Why-.mp3")
    #expect(library.destinationEpisodes.contains { $0.title == "Someone Else’s" })
  }

  @Test(.timeLimit(.minutes(1)))
  func statusFollowsATransfer() async throws {
    let first = PodcastEpisode.sample("First", size: 100)
    let second = PodcastEpisode.sample("Second")
    let (events, transfer) = AsyncThrowingStream.makeStream(of: TransferEvent.self)
    let library = withDependencies {
      $0.podcastLibrary = PodcastLibraryClient { [first, second] }
      $0.transferClient = TransferClient { _, _ in events }
      $0.destinationClient = DestinationClient(
        listEpisodes: { _ in [] },
        deleteEpisode: { _ in },
        transferredFiles: { _, _ in [second.id: second.fileURL] }
      )
    } operation: {
      PodcastTransferViewModel()
    }
    try await library.setDestination(player)
    let task = Task { await library.transfer([first, second]) }

    transfer.yield(.started(first.id))
    transfer.yield(.wrote(first.id, bytes: 25))
    await waitUntil { library.status(of: first) == .copying(0.25) }
    #expect(library.status(of: second) == .waiting)

    transfer.yield(.finished(first.id, .failed("Read error")))
    transfer.yield(.finished(second.id, .skipped))
    transfer.finish()
    await task.value
    #expect(library.status(of: first) == .failed("Read error"))
    #expect(library.status(of: second) == .transferred)
    #expect(library.status(of: .sample("Other")) == nil)

    await library.refresh()
    #expect(library.status(of: first) == nil)
  }

  @Test
  func aTransferThatCannotGoOnFails() async throws {
    let error = DestinationDisconnected(destination: Destination(player))
    let telemetry = LockIsolated<[TelemetryEvent]>([])
    let library = withDependencies {
      $0.transferClient = TransferClient { _, _ in .finished(throwing: error) }
      $0.destinationClient = .preview
      $0.telemetryClient.track = { event in telemetry.withValue { $0.append(event) } }
    } operation: {
      PodcastTransferViewModel()
    }
    try await library.setDestination(player)

    await library.transfer([.sample("Episode")])

    #expect(library.transferState == .failed("“Player” isn’t connected."))
    #expect(telemetry.value.last == .transferFailed(reason: .transferError, selectedCount: 1))
  }

  @Test
  func deletesTheRestWhenOneCannotBeDeleted() async throws {
    let destination = try makeTempDirectory()
    defer { try? FileManager.default.removeItem(at: destination) }
    for title in ["A", "B", "C"] {
      try writeTempFile(at: destination.appendingPathComponent("Show/\(title).mp3"))
    }
    let library = withDependencies {
      $0.destinationClient = .live()
    } operation: {
      PodcastTransferViewModel()
    }
    try await library.setDestination(destination)
    let missing = PodcastEpisode.sample("Missing", at: destination.appendingPathComponent("D.mp3"))
    let deleted = library.destinationEpisodes.filter { $0.title != "B" }
    #expect(deleted.count == 2)

    await #expect(throws: CocoaError.self) { try await library.delete([missing] + deleted) }

    #expect(library.destinationEpisodes.map(\.title) == ["B"])
    #expect(
      try FileManager.default.contentsOfDirectory(
        atPath: destination.appendingPathComponent("Show").path
      ) == ["B.mp3"]
    )
  }

  @Test
  func deletesOnlyCopiesAtTheDestination() async throws {
    let deleted = LockIsolated<[URL]>([])
    let library = withDependencies {
      $0.destinationClient = DestinationClient(
        listEpisodes: { _ in [] },
        deleteEpisode: { url in deleted.withValue { $0.append(url) } }
      )
    } operation: {
      PodcastTransferViewModel()
    }
    try await library.setDestination(player)
    let download = PodcastLibraryPaths.defaultApplePodcastsDirectory()
      .appendingPathComponent("1.mp3")
    let elsewhere = URL(fileURLWithPath: "/Volumes/Player/podcasts-2/1.mp3")

    await #expect(throws: DeletionRefused.inPodcastsLibrary) {
      try await library.delete([.sample("Download", at: download)])
    }
    await #expect(throws: DeletionRefused.notAtDestination(Destination(player))) {
      try await library.delete([.sample("Elsewhere", at: elsewhere)])
    }
    #expect(deleted.value.isEmpty)

    let copy = player.appendingPathComponent("Show/1.mp3")
    try await library.delete([.sample("Copy", at: copy)])
    #expect(deleted.value == [copy])
  }

  @Test(.timeLimit(.minutes(1)))
  func forgetsTheOldDestinationBeforeReadingTheNewOne() async throws {
    let old = URL(fileURLWithPath: "/Volumes/Old/podcasts")
    let library = withDependencies {
      $0.destinationClient = DestinationClient(
        listEpisodes: { url in
          if url != old { try await Task.never() }
          return [.sample("Episode")]
        },
        deleteEpisode: { _ in }
      )
      $0.volumeClient.ejectableVolume = { $0.deletingLastPathComponent() }
    } operation: {
      PodcastTransferViewModel()
    }
    try await library.setDestination(old)
    #expect(library.destinationEpisodes.count == 1)
    #expect(library.ejectableVolume != nil)

    let task = Task { try await library.setDestination(player) }
    await waitUntil { library.destination == Destination(player) }
    #expect(library.destinationStatus == .loading)
    #expect(library.destinationEpisodes.isEmpty)
    #expect(library.ejectableVolume == nil)
    task.cancel()
    try await task.value
  }

  @Test
  func aWindowThatOpensLaterLoadsAgain() async throws {
    let episodes = LockIsolated<[PodcastEpisode]>([.sample("Old")])
    let isConnected = LockIsolated(false)
    let library = withDependencies {
      $0.podcastLibrary = PodcastLibraryClient { episodes.value }
      $0.destinationClient = .preview
      $0.transferClient = .preview
      $0.volumeClient.isConnected = { _ in isConnected.value }
    } operation: {
      PodcastTransferViewModel()
    }
    try await library.setDestination(player)
    await library.task()
    await library.transfer([.sample("Old")])
    #expect(library.destinationStatus == .disconnected)

    episodes.setValue([.sample("New")])
    isConnected.setValue(true)
    await library.task()

    #expect(library.episodes.map(\.title) == ["New"])
    #expect(library.destinationStatus == .ready)
    #expect(library.transferState != .idle, "The last transfer’s result stays")
  }

  @Test
  func saysThatATransferEndedBeforeReadingTheDestinationAgain() async throws {
    let events = LockIsolated<[String]>([])
    let library = withDependencies {
      $0.transferClient = .preview
      $0.destinationClient = DestinationClient(
        listEpisodes: { _ in
          events.withValue { $0.append("read") }
          return []
        },
        deleteEpisode: { _ in }
      )
      $0.feedbackClient.transferEnded = { text, hasCopied in
        events.withValue { $0.append("\(text), \(hasCopied)") }
      }
    } operation: {
      PodcastTransferViewModel()
    }
    try await library.setDestination(player)
    await library.transfer([.sample("Episode")])
    #expect(events.value == ["read", "Copied 1 episode, true", "read"])
  }

  @Test
  func anUnreadableDestinationSaysWhy() async throws {
    let library = withDependencies {
      $0.destinationClient = DestinationClient(
        listEpisodes: { _ in throw SomeError() },
        deleteEpisode: { _ in }
      )
    } operation: {
      PodcastTransferViewModel()
    }
    try await library.setDestination(player)
    #expect(library.destinationStatus == .failed("Something went wrong."))
  }

  @Test
  func ejectingDisconnectsTheDestination() async throws {
    let isConnected = LockIsolated(true)
    let library = withDependencies {
      $0.destinationClient = DestinationClient(
        listEpisodes: { _ in [.sample("Episode")] },
        deleteEpisode: { _ in }
      )
      $0.volumeClient = VolumeClient(
        isConnected: { _ in isConnected.value },
        ejectableVolume: { $0.deletingLastPathComponent() },
        eject: { volume in
          #expect(volume.path == "/Volumes/Player")
          isConnected.setValue(false)
        },
        changes: { .finished }
      )
    } operation: {
      PodcastTransferViewModel()
    }
    try await library.setDestination(player)
    #expect(library.destinationStatus == .ready)
    #expect(library.destinationEpisodes.count == 1)

    try await library.eject()

    #expect(library.destinationStatus == .disconnected)
    #expect(library.destinationEpisodes.isEmpty)
    #expect(library.ejectableVolume == nil)
    #expect(library.destination == Destination(player))
  }

  @Test(.timeLimit(.minutes(1)))
  func noticesWhenADiskIsConnected() async throws {
    let isConnected = LockIsolated(false)
    let checks = LockIsolated(0)
    let (changes, disks) = AsyncStream.makeStream(of: Void.self)
    let library = withDependencies {
      $0.podcastLibrary = .preview
      $0.destinationClient = .preview
      $0.volumeClient = .preview
      $0.volumeClient.isConnected = { _ in
        checks.withValue { $0 += 1 }
        return isConnected.value
      }
      $0.volumeClient.changes = { changes }
    } operation: {
      PodcastTransferViewModel()
    }
    try await library.setDestination(player)
    #expect(library.destinationStatus == .disconnected)
    let task = Task { await library.task() }
    // Once for setting the destination, and once for the first load, which mustn’t find the disk.
    await waitUntil { checks.value == 2 }

    isConnected.setValue(true)
    disks.yield()
    await waitUntil { library.destinationStatus == .ready }

    disks.finish()
    await task.value
  }
}

struct SomeError: LocalizedError {
  var errorDescription: String? { "Something went wrong." }
}

/// Lets other tasks run until `condition` is true, or a test’s time limit is up.
@MainActor
func waitUntil(_ condition: () -> Bool) async {
  while !condition(), !Task.isCancelled { await Task.yield() }
}
