import Dependencies
import DependenciesTestSupport
import Foundation
import PodcastTransferCore
import PodcastTransferTelemetry
import Testing

@testable import PodcastTransferFeature

@MainActor
@Suite(.dependencies)
struct WindowModelTests {
  private let player = URL(fileURLWithPath: "/Volumes/Player/podcasts")
  private let water = PodcastEpisode.sample("Open Water", from: "Lane Four", daysAgo: 1)
  private let fog = PodcastEpisode.sample("Forty Miles of Fog", from: "Night Ferry", daysAgo: 2)
  private let turns = PodcastEpisode.sample("Turns, Slowly", from: "Lane Four", daysAgo: 3)

  /// A window on a library with three episodes from two shows.
  private func makeWindow(
    _ prepare: (inout DependencyValues) -> Void = { _ in }
  ) async -> WindowModel {
    let episodes = [water, fog, turns]
    return await withDependencies {
      $0.podcastLibrary = PodcastLibraryClient { episodes }
      $0.transferClient = .preview
      $0.destinationClient = .preview
      prepare(&$0)
    } operation: {
      let library = PodcastTransferViewModel()
      await library.refresh()
      return WindowModel(library: library)
    }
  }

  // MARK: Showing episodes

  @Test
  func anEmptyLibraryStillShowsTheDestination() async throws {
    let copied = PodcastEpisode.sample("Copied", from: "Night Ferry")
    let window = await makeWindow {
      $0.podcastLibrary = PodcastLibraryClient { [] }
      $0.destinationClient.listEpisodes = { _ in [copied] }
    }
    try await window.library.setDestination(player)
    window.sidebarSelection = .destination
    #expect(window.isBrowsing)
    #expect(window.visibleEpisodes == [copied])

    let locked = await makeWindow {
      $0.libraryAccess.isGranted = { false }
      $0.podcastLibrary = PodcastLibraryClient { nil }
    }
    await locked.library.task()
    #expect(!locked.isBrowsing)
  }

  @Test
  func showsWhatIsSelectedInTheSidebar() async throws {
    let copied = PodcastEpisode.sample("Copied", from: "Night Ferry")
    let window = await makeWindow {
      $0.destinationClient.listEpisodes = { _ in [copied] }
    }
    try await window.library.setDestination(player)
    #expect(window.visibleEpisodes == [water, fog, turns])
    #expect(window.sections.map(\.title) == ["Lane Four", "Night Ferry"])
    #expect(window.title == "All Episodes")
    #expect(window.subtitle == "2 shows")

    window.selection = [water.id]
    window.sidebarSelection = .show("Night Ferry")
    #expect(window.visibleEpisodes == [fog])
    #expect(window.title == "Night Ferry")
    #expect(window.selection.isEmpty)

    window.sidebarSelection = .destination
    #expect(window.visibleEpisodes == [copied])
    #expect(window.title == "podcasts")
    #expect(window.subtitle == "/Volumes/Player/podcasts")
  }

  @Test
  func showsAllEpisodesWhenAShowsLastDownloadIsGone() async {
    let episodes = LockIsolated([water, fog])
    let window = await makeWindow {
      $0.podcastLibrary = PodcastLibraryClient { episodes.value }
    }
    window.sidebarSelection = .show("Night Ferry")

    episodes.setValue([water])
    await window.library.refresh()

    #expect(window.item == .allEpisodes)
    #expect(window.visibleEpisodes == [water])
  }

  @Test
  func aSearchHidesEpisodesFromTheSelectionToo() async {
    let window = await makeWindow()
    #expect(window.countText == "3 episodes")

    window.selection = [water.id, fog.id]
    #expect(window.countText == "2 of 3 episodes selected")

    window.searchText = "lane "
    #expect(window.visibleEpisodes == [water, turns])
    #expect(window.selectedEpisodes == [water])
    #expect(window.countText == "1 of 3 episodes selected")

    window.selection = []
    #expect(window.countText == "2 of 3 episodes")
  }

  // MARK: Usage data

  @Test
  func sendsWhatPeopleDoButNotWhatIsRestored() async {
    let telemetry = LockIsolated<[TelemetryEvent]>([])
    let window = await makeWindow {
      $0.telemetryClient.track = { event in telemetry.withValue { $0.append(event) } }
    }
    window.restore(presentation: .table, isInspectorPresented: true)
    window.selection = [water.id]
    #expect(telemetry.value.isEmpty)

    window.selection = Set(window.visibleEpisodes.map(\.id))
    window.deselectAllButtonTapped()
    window.presentation = .grouped
    window.isInspectorPresented = false
    window.openPodcastsButtonTapped()
    await window.refreshButtonTapped()
    #expect(
      telemetry.value == [
        .selectionAction(.selectAll),
        .selectionAction(.clearSelection),
        .viewModeChanged(.grouped),
        .destinationInspectorToggled(isPresented: false),
        .toolbarAction(.openPodcasts),
        .toolbarAction(.refresh),
      ]
    )
  }

  // MARK: Transfer

  @Test
  func transferAsksForADestinationThenCopies() async {
    let window = await makeWindow()
    window.selection = [water.id, fog.id]

    await window.transferButtonTapped()
    #expect(window.isChoosingDestination)
    #expect(window.library.transferState == .idle)

    await window.destinationChosen(.success(player))
    #expect(
      window.library.transferState
        == .finished(TransferOutcome(destination: player, copied: 2, skipped: 0, failed: []))
    )
  }

  @Test(.timeLimit(.minutes(1)))
  func transferDoesNotWaitToReadTheDestination() async {
    let window = await makeWindow {
      $0.destinationClient.listEpisodes = { _ in try await Task.never() }
    }
    window.selection = [water.id]
    await window.transferButtonTapped()
    let task = Task { await window.destinationChosen(.success(player)) }

    await waitUntil {
      if case .finished = window.library.transferState { true } else { false }
    }
    task.cancel()
    await task.value
  }

  @Test
  func aFolderInThePodcastsLibraryIsRefused() async {
    let window = await makeWindow()
    window.selection = [water.id]
    await window.transferButtonTapped()

    let library = PodcastLibraryPaths.defaultApplePodcastsDirectory()
    await window.destinationChosen(.success(library))

    #expect(window.alert?.title == "Couldn’t Use That Folder")
    #expect(window.library.destination == nil)
    #expect(window.library.transferState == .idle)
  }

  @Test
  func transferGoesInTheOrderShown() async throws {
    let transferred = LockIsolated<[[PodcastEpisode]]>([])
    let window = await makeWindow {
      $0.transferClient = TransferClient { episodes, _ in
        transferred.withValue { $0.append(episodes) }
        return .finished(throwing: nil)
      }
    }
    try await window.library.setDestination(player)
    window.selection = Set(window.visibleEpisodes.map(\.id))

    await window.transferButtonTapped()
    window.presentation = .table
    window.sortOrder = [KeyPathComparator(\.title)]
    await window.transferButtonTapped()

    #expect(transferred.value == [[water, turns, fog], [fog, water, turns]])
  }

  @Test
  func choosingADestinationDoesNotTransferByItself() async {
    let window = await makeWindow()
    window.selection = [water.id]
    // Someone cancels the panel that Transfer shows, then chooses a destination from the menu.
    await window.transferButtonTapped()
    window.isChoosingDestination = false
    window.chooseDestinationButtonTapped()

    await window.destinationChosen(.success(player))

    #expect(window.library.destination == Destination(player))
    #expect(window.library.transferState == .idle)
  }

  @Test
  func transferNeedsASelectionAndAConnectedDisk() async throws {
    let isConnected = LockIsolated(true)
    let window = await makeWindow {
      $0.volumeClient.isConnected = { _ in isConnected.value }
    }
    try await window.library.setDestination(player)
    #expect(!window.canTransfer)

    window.selection = [water.id]
    #expect(window.canTransfer)
    #expect(window.transferHelp == "Copy 1 episode to “podcasts” (⌘↩)")

    isConnected.setValue(false)
    await window.library.refresh()
    #expect(!window.canTransfer)
    #expect(window.transferHelp == "Connect “Player” to transfer episodes to it")
  }

  @Test(arguments: [
    (1, 0, 0, "Copied 1 episode"),
    (3, 2, 0, "Copied 3 episodes, 2 already there"),
    (0, 1, 0, "1 episode already there"),
    (0, 0, 2, "2 episodes couldn’t be copied"),
    (20, 7, 2, "Copied 20 episodes, 7 already there, 2 couldn’t be copied"),
  ])
  func saysHowATransferWent(copied: Int, skipped: Int, failed: Int, text: String) {
    let failure = TransferFailure(source: player, reason: "Read error")
    let outcome = TransferOutcome(
      destination: player,
      copied: copied,
      skipped: skipped,
      failed: Array(repeating: failure, count: failed)
    )
    #expect(outcome.text == text)
  }

  // MARK: Destination

  @Test
  func aFailedEjectShowsAnAlert() async throws {
    let window = await makeWindow {
      $0.volumeClient.ejectableVolume = { $0.deletingLastPathComponent() }
      $0.volumeClient.eject = { _ in throw SomeError() }
    }
    #expect(!window.canEject)
    try await window.library.setDestination(player)
    #expect(window.canEject)

    await window.ejectButtonTapped()

    #expect(
      window.alert
        == AlertMessage(title: "Couldn’t Eject “Player”", message: "Something went wrong.")
    )
    #expect(window.canEject)
  }

  @Test
  func aRefusedLibraryFolderShowsAnAlert() async {
    let window = await makeWindow {
      $0.libraryAccess.grant = { _ in throw SomeError() }
    }
    await window.libraryFolderChosen(player)
    #expect(window.alert?.message == "Something went wrong.")
  }

  // MARK: Delete

  /// An episode’s copy at the destination.
  private func copy(of episode: PodcastEpisode) -> PodcastEpisode {
    .sample(
      episode.title,
      from: episode.podcastTitle,
      at: episode.transferredFileURL(in: player)
    )
  }

  @Test
  func deletingAsksFirst() async throws {
    let water = copy(of: water)
    let fog = copy(of: fog)
    let files = LockIsolated([water, fog])
    let window = await makeWindow {
      $0.destinationClient.listEpisodes = { _ in files.value }
      $0.destinationClient.deleteEpisode = { url in
        files.withValue { $0.removeAll { $0.fileURL == url } }
      }
    }
    try await window.library.setDestination(player)
    window.selection = [self.water.id]
    #expect(!window.canDelete, "Episodes in the library can’t be deleted")
    window.deleteButtonTapped()
    #expect(window.deletion == nil)

    window.sidebarSelection = .destination
    window.selection = [water.id]
    window.deleteButtonTapped()
    #expect(window.deletion == [water])
    #expect(window.deletionTitle == "Delete “Open Water”?")
    #expect(files.value == [water, fog])

    await window.deletionConfirmed([water])
    #expect(window.deletion == nil)
    #expect(files.value == [fog])
    #expect(window.visibleEpisodes == [fog])
    #expect(window.selection.isEmpty)
    #expect(window.alert == nil)
  }

  @Test
  func aFailedDeletionShowsAnAlertAndKeepsTheSelection() async throws {
    let episodes = [copy(of: water), copy(of: fog)]
    let window = await makeWindow {
      $0.destinationClient.listEpisodes = { _ in episodes }
      $0.destinationClient.deleteEpisode = { _ in throw SomeError() }
    }
    try await window.library.setDestination(player)
    window.sidebarSelection = .destination
    window.selection = Set(episodes.map(\.id))
    window.deleteButtonTapped()
    #expect(window.deletionTitle == "Delete 2 episodes?")

    await window.deletionConfirmed(episodes)

    #expect(
      window.alert
        == AlertMessage(
          title: "Couldn’t Delete Some Episodes",
          message: "Something went wrong."
        )
    )
    #expect(window.selection == Set(episodes.map(\.id)))
  }

  // MARK: Jump To

  @Test
  func revealingAnEpisodeMakesItVisible() async {
    let window = await makeWindow()
    window.searchText = "fog"
    window.reveal(turns)
    #expect(window.searchText.isEmpty)
    #expect(window.item == .allEpisodes)
    #expect(window.selection == [turns.id])

    window.sidebarSelection = .show("Night Ferry")
    window.reveal(turns)
    #expect(window.item == .show("Lane Four"))
    #expect(window.selection == [turns.id])

    let request = window.scrollRequest
    window.reveal(turns)
    #expect(window.scrollRequest != request, "Asking again scrolls again")
  }

  @Test
  func jumpsToPlacesAndEpisodes() async throws {
    let window = await makeWindow()
    try await window.library.setDestination(player)
    #expect(
      window.paletteResults(for: "").map(\.item.name)
        == ["All Episodes", "podcasts", "Lane Four", "Night Ferry"]
    )

    window.isPalettePresented = true
    window.searchText = "water"
    window.paletteItemChosen(try #require(window.paletteResults(for: "night").first?.item))
    #expect(window.item == .show("Night Ferry"))
    #expect(window.searchText.isEmpty)
    #expect(!window.isPalettePresented)

    window.paletteItemChosen(try #require(window.paletteResults(for: "turns").first?.item))
    #expect(window.selection == [turns.id])
  }

  @Test
  func readsTheHighlightedResultToVoiceOver() async {
    let spoken = LockIsolated<[String]>([])
    let window = await makeWindow {
      $0.feedbackClient.announce = { text in spoken.withValue { $0.append(text) } }
    }
    window.paletteHighlightChanged(to: window.paletteResults(for: "fog").first?.item)
    window.paletteHighlightChanged(to: window.paletteResults(for: "xyz").first?.item)
    #expect(spoken.value == ["Forty Miles of Fog, Night Ferry, Episode", "Nothing matches"])
  }

  @Test
  func ranksJumpToResults() async {
    let episodes: [PodcastEpisode] = [
      .sample("The Train to Nowhere"),
      .sample("Night Rain"),
      .sample("Rainmakers"),
      .sample("Seeds Worth Stealing"),
      .sample("Running Around in Nice"),
      .sample("Café Rain", from: "Rain"),
    ]
    let window = await makeWindow {
      $0.podcastLibrary = PodcastLibraryClient { episodes }
    }
    #expect(
      window.paletteResults(for: "rain").map(\.item.name) == [
        "Rain", "Rainmakers", "Café Rain", "Night Rain", "The Train to Nowhere",
        "Running Around in Nice",
      ]
    )
    #expect(window.paletteResults(for: "cafe").map(\.item.name) == ["Café Rain"])
    #expect(window.paletteResults(for: "cafe").first?.offsets == [0, 1, 2, 3])
    #expect(window.paletteResults(for: "xyz").isEmpty)
  }
}
