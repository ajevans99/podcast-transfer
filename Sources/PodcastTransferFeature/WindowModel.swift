import Dependencies
import Foundation
import Observation
import PodcastTransferCore
import PodcastTransferTelemetry

/// What one window shows: the item selected in its sidebar, the episodes that match its search,
/// and which of those are selected.
@Observable
@MainActor
public final class WindowModel {
  public let library: PodcastTransferViewModel

  @ObservationIgnored @Dependency(\.telemetryClient) private var telemetryClient
  @ObservationIgnored @Dependency(\.feedbackClient) private var feedbackClient

  public init(library: PodcastTransferViewModel) {
    self.library = library
  }

  private var isRestoring = false

  /// Puts back what the window had when it was last open.
  public func restore(presentation: Presentation, isInspectorPresented: Bool) {
    isRestoring = true
    defer { isRestoring = false }
    self.presentation = presentation
    self.isInspectorPresented = isInspectorPresented
  }

  // MARK: Sidebar

  public enum SidebarItem: Hashable, Sendable {
    case allEpisodes
    case destination
    case show(Show.ID)
  }

  private var chosenItem = SidebarItem.allEpisodes

  /// What the window shows. It falls back to all episodes when a show’s last download is gone.
  public var item: SidebarItem {
    switch chosenItem {
    case .show(let id) where !library.shows.contains { $0.id == id }: .allEpisodes
    case .destination where library.destination == nil: .allEpisodes
    default: chosenItem
    }
  }

  public var sidebarSelection: SidebarItem? {
    get { item }
    set {
      guard let newValue else { return }
      if newValue != item { selection = [] }
      chosenItem = newValue
    }
  }

  public var show: Show? {
    guard case .show(let id) = item else { return nil }
    return library.shows.first { $0.id == id }
  }

  /// Whether the window shows the library and the destination, instead of asking for access.
  public var isBrowsing: Bool { library.libraryStatus != .needsAccess }

  // MARK: Episodes

  /// The same names as the old Grouped and Table views, which saved windows and usage data use.
  public enum Presentation: String, CaseIterable, Sendable {
    case grouped
    case table
  }

  public var presentation = Presentation.grouped {
    didSet {
      guard presentation != oldValue, !isRestoring else { return }
      telemetryClient.track(.viewModeChanged(presentation == .table ? .table : .grouped))
    }
  }

  public var searchText = ""
  public var isSearching = false

  /// How the table is sorted. The list always has the newest episodes first.
  public var sortOrder = [KeyPathComparator(\PodcastEpisode.createdAtSortable, order: .reverse)]

  public var selection: Set<PodcastEpisode.ID> = [] {
    didSet {
      guard selection.count > oldValue.count + 1,
        selection.count == visibleEpisodes.count
      else { return }
      telemetryClient.track(.selectionAction(.selectAll))
    }
  }

  /// The episodes that match the sidebar’s selection and the search, newest first.
  public var visibleEpisodes: [PodcastEpisode] {
    let query = searchText.trimmingCharacters(in: .whitespaces)
    return allEpisodes.filter {
      query.isEmpty || $0.title.localizedStandardContains(query)
        || $0.podcastTitle.localizedStandardContains(query)
    }
  }

  /// What ``visibleEpisodes`` would be without a search.
  public var allEpisodes: [PodcastEpisode] {
    switch item {
    case .allEpisodes: library.episodes
    case .destination: library.destinationEpisodes
    case .show(let id): library.episodes.filter { $0.podcastTitle == id }
    }
  }

  /// ``visibleEpisodes`` by show. The show with the newest episode is first.
  public var sections: [EpisodeSection] {
    var sections: [EpisodeSection] = []
    var indices: [String: Int] = [:]
    for episode in visibleEpisodes {
      if let index = indices[episode.podcastTitle] {
        sections[index].episodes.append(episode)
      } else {
        indices[episode.podcastTitle] = sections.count
        sections.append(EpisodeSection(title: episode.podcastTitle, episodes: [episode]))
      }
    }
    return sections
  }

  /// The visible episodes with these IDs, in the order they’re shown.
  public func visibleEpisodes(withIDs ids: Set<PodcastEpisode.ID>) -> [PodcastEpisode] {
    let episodes =
      switch presentation {
      case .grouped: sections.flatMap(\.episodes)
      case .table: visibleEpisodes.sorted(using: sortOrder)
      }
    return episodes.filter { ids.contains($0.id) }
  }

  /// The selected episodes that are visible. A search leaves out the ones it hides.
  public var selectedEpisodes: [PodcastEpisode] {
    selection.isEmpty ? [] : visibleEpisodes.filter { selection.contains($0.id) }
  }

  public func deselectAllButtonTapped() {
    guard !selection.isEmpty else { return }
    telemetryClient.track(.selectionAction(.clearSelection))
    selection = []
  }

  /// An episode to scroll to. The number makes each request different from the last.
  public struct ScrollRequest: Equatable, Sendable {
    public var episode: PodcastEpisode.ID
    var number: Int
  }

  public private(set) var scrollRequest: ScrollRequest?

  /// Selects an episode and scrolls to it, clearing a search or going to its show if it isn’t
  /// visible.
  public func reveal(_ episode: PodcastEpisode) {
    if !visibleEpisodes.contains(where: { $0.id == episode.id }) {
      searchText = ""
    }
    if !visibleEpisodes.contains(where: { $0.id == episode.id }) {
      sidebarSelection = .show(episode.podcastTitle)
    }
    selection = [episode.id]
    scrollRequest = ScrollRequest(
      episode: episode.id,
      number: (scrollRequest?.number ?? 0) + 1
    )
  }

  // MARK: Inspector

  public var isInspectorPresented = false {
    didSet {
      guard isInspectorPresented != oldValue, !isRestoring else { return }
      telemetryClient.track(.destinationInspectorToggled(isPresented: isInspectorPresented))
    }
  }

  // MARK: Jump To

  public var isPalettePresented = false

  /// Has VoiceOver read what Return opens. The keyboard stays in the palette’s field, so VoiceOver
  /// doesn’t by itself.
  public func paletteHighlightChanged(to item: PaletteItem?) {
    let text = item.map {
      [$0.name, $0.context, $0.kind].compactMap { $0 }.joined(separator: ", ")
    }
    feedbackClient.announce(text ?? String(localized: "Nothing matches"))
  }

  public func paletteItemChosen(_ item: PaletteItem) {
    isPalettePresented = false
    switch item.target {
    case .sidebar(let item):
      searchText = ""
      sidebarSelection = item
    case .episode(let episode): reveal(episode)
    }
  }

  // MARK: Library

  public func refreshButtonTapped() async {
    telemetryClient.track(.toolbarAction(.refresh))
    await library.refresh()
  }

  public func openPodcastsButtonTapped() {
    telemetryClient.track(.toolbarAction(.openPodcasts))
  }

  public func libraryFolderChosen(_ folder: URL) async {
    do {
      try await library.grantLibraryAccess(folder)
    } catch {
      alert = AlertMessage(
        title: String(localized: "Couldn’t Get Access to Your Podcasts"),
        message: error.localizedDescription
      )
    }
  }

  // MARK: Transfer

  /// Whether the Transfer button does anything. Without a destination, it asks for one.
  public var canTransfer: Bool {
    item != .destination && canTransfer(selectedEpisodes)
  }

  public func canTransfer(_ episodes: [PodcastEpisode]) -> Bool {
    !episodes.isEmpty && !library.isTransferring && !library.isEjecting
      && library.destinationStatus != .disconnected
  }

  public func transferButtonTapped() async {
    await transferButtonTapped(for: visibleEpisodes(withIDs: selection))
  }

  public func transferButtonTapped(for episodes: [PodcastEpisode]) async {
    guard canTransfer(episodes) else { return }
    guard library.destination != nil else {
      episodesAwaitingDestination = episodes
      isChoosingDestination = true
      return
    }
    await library.transfer(episodes)
  }

  // MARK: Destination

  public var isChoosingDestination = false
  /// The episodes to transfer once a destination is chosen, when Transfer asked for one.
  public private(set) var episodesAwaitingDestination: [PodcastEpisode] = []

  /// Where to start looking for a destination: the current one, or the home folder.
  public var suggestedDestination: URL {
    if library.destinationStatus == .ready, let destination = library.destination {
      return destination.url
    }
    return FileManager.default.homeDirectoryForCurrentUser
  }

  /// Whether nothing is using the destination.
  public var canChooseDestination: Bool { !library.isTransferring && !library.isEjecting }

  public func chooseDestinationButtonTapped() {
    guard canChooseDestination else { return }
    episodesAwaitingDestination = []
    isChoosingDestination = true
  }

  public func destinationChosen(_ result: Result<URL, any Error>) async {
    let episodes = episodesAwaitingDestination
    episodesAwaitingDestination = []
    do {
      try library.changeDestination(to: result.get())
    } catch {
      alert = AlertMessage(
        title: String(localized: "Couldn’t Use That Folder"),
        message: error.localizedDescription
      )
      return
    }
    // A transfer doesn’t wait to know what’s in the folder, which can take a while to read.
    async let isLoaded: Void = library.loadDestination()
    await transferButtonTapped(for: episodes)
    await isLoaded
  }

  /// Whether there’s a disk to eject and nothing is being copied to it.
  public var canEject: Bool {
    library.ejectableVolume != nil && !library.isEjecting && !library.isTransferring
  }

  public func ejectButtonTapped() async {
    guard canEject, let destination = library.destination else { return }
    telemetryClient.track(.toolbarAction(.eject))
    do {
      try await library.eject()
    } catch {
      alert = AlertMessage(
        title: String(localized: "Couldn’t Eject “\(destination.deviceName)”"),
        message: error.localizedDescription
      )
    }
  }

  // MARK: Delete

  /// The episodes to delete from the destination once it’s confirmed.
  public var deletion: [PodcastEpisode]?

  public var canDelete: Bool {
    item == .destination && !selectedEpisodes.isEmpty && !library.isTransferring
  }

  public func deleteButtonTapped() {
    deleteButtonTapped(for: selectedEpisodes)
  }

  public func deleteButtonTapped(for episodes: [PodcastEpisode]) {
    guard item == .destination, !episodes.isEmpty, !library.isTransferring else { return }
    deletion = episodes
  }

  public func deletionConfirmed(_ episodes: [PodcastEpisode]) async {
    deletion = nil
    do {
      try await library.delete(episodes)
    } catch {
      alert = AlertMessage(
        title: episodes.count == 1
          ? String(localized: "Couldn’t Delete “\(episodes[0].title)”")
          : String(localized: "Couldn’t Delete Some Episodes"),
        message: error.localizedDescription
      )
    }
    selection = selection.intersection(allEpisodes.map(\.id))
  }

  // MARK: Alerts

  public var alert: AlertMessage?
}

/// A problem that someone has to acknowledge.
public struct AlertMessage: Equatable, Sendable {
  public var title: String
  public var message: String

  public init(title: String, message: String) {
    self.title = title
    self.message = message
  }
}

/// A show’s episodes in the list.
public struct EpisodeSection: Identifiable, Equatable, Sendable {
  public var title: String
  public var episodes: [PodcastEpisode]

  public var id: String { title }
}
