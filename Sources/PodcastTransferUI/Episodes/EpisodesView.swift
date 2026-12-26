import PodcastTransferCore
import PodcastTransferFeature
import SwiftUI

/// The middle of the window: the episodes for the sidebar’s selection, or why there are none.
struct EpisodesView: View {
  @Bindable var window: WindowModel
  var grantAccess: () -> Void

  private var library: PodcastTransferViewModel { window.library }

  var body: some View {
    // The bar is below the episodes instead of over them, or selected rows would color it.
    VStack(spacing: 0) {
      content
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      StatusBar(window: window)
    }
    .background { ContentBackground().ignoresSafeArea() }
  }

  @ViewBuilder private var content: some View {
    if window.allEpisodes.isEmpty {
      reasonForNoEpisodes
        // The edge between this and the inspector would show through the search field.
        .clearToolbarBackground(!window.isInspectorPresented)
    } else {
      episodes
    }
  }

  @ViewBuilder private var reasonForNoEpisodes: some View {
    if window.item == .destination, let destination = library.destination {
      switch library.destinationStatus {
      case .loading:
        ProgressView()
          .modifier(DelayedAppearance())
      case .ready, .notChosen:
        ContentUnavailableView(
          "No Episodes",
          systemImage: "tray",
          description: Text("Episodes you transfer to “\(destination.name)” appear here.")
        )
      case .disconnected:
        ContentUnavailableView {
          Label(
            "“\(destination.deviceName)” Isn’t Connected",
            systemImage: "externaldrive.badge.xmark"
          )
        } description: {
          Text("Connect it to see its episodes and transfer more.")
        } actions: {
          Button("Choose Another Folder…") { window.chooseDestinationButtonTapped() }
            .disabled(!window.canChooseDestination)
        }
      case .failed(let reason):
        ContentUnavailableView {
          Label("Couldn’t Read “\(destination.name)”", systemImage: "exclamationmark.triangle")
        } description: {
          Text(reason)
        } actions: {
          Button("Try Again") { Task { await window.refreshButtonTapped() } }
          Button("Choose Another Folder…") { window.chooseDestinationButtonTapped() }
            .disabled(!window.canChooseDestination)
        }
      }
    } else {
      switch library.libraryStatus {
      case .loading, .needsAccess, .loaded:
        ProgressView()
          .modifier(DelayedAppearance())
      case .empty:
        ContentUnavailableView {
          Label("No Downloaded Episodes", systemImage: "arrow.down.circle")
        } description: {
          Text("Download episodes in Apple Podcasts, then refresh.")
        } actions: {
          Button("Open Podcasts") {
            window.openPodcastsButtonTapped()
            PodcastsApp.open()
          }
          Button("Refresh") { Task { await window.refreshButtonTapped() } }
        }
      case .failed(let reason):
        ContentUnavailableView {
          Label("Couldn’t Read Your Podcasts", systemImage: "exclamationmark.triangle")
        } description: {
          Text(reason)
        } actions: {
          Button("Try Again") { Task { await window.refreshButtonTapped() } }
          Button("Grant Access Again…", action: grantAccess)
        }
      }
    }
  }

  private var episodes: some View {
    ZStack {
      switch window.presentation {
      case .grouped: EpisodeList(window: window)
      case .table: EpisodeTable(window: window)
      }
    }
    .overlay {
      if window.visibleEpisodes.isEmpty {
        ContentUnavailableView.search(text: window.searchText)
      }
    }
  }
}

/// What the list and the table have in common: menus, keys, and opening the inspector.
struct EpisodeActions: ViewModifier {
  var window: WindowModel

  func body(content: Content) -> some View {
    content
      .contextMenu(forSelectionType: PodcastEpisode.ID.self) { ids in
        let episodes = window.visibleEpisodes(withIDs: ids)
        if !episodes.isEmpty {
          if window.item == .destination {
            menuItems(for: episodes)
            Divider()
            Button("Delete…", role: .destructive) { window.deleteButtonTapped(for: episodes) }
              .disabled(window.library.isTransferring)
          } else {
            Button("Transfer") { Task { await window.transferButtonTapped(for: episodes) } }
              .disabled(!window.canTransfer(episodes))
            Divider()
            menuItems(for: episodes)
          }
        }
      } primaryAction: { _ in
        window.isInspectorPresented = true
      }
      .onDeleteCommand(perform: window.canDelete ? { window.deleteButtonTapped() } : nil)
      .onExitCommand { window.deselectAllButtonTapped() }
  }

  @ViewBuilder private func menuItems(for episodes: [PodcastEpisode]) -> some View {
    Button("Show Details") {
      window.selection = Set(episodes.map(\.id))
      window.isInspectorPresented = true
    }
    Button("Show in Finder") {
      NSWorkspace.shared.activateFileViewerSelecting(episodes.map(\.fileURL))
    }
  }
}
