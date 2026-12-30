import PodcastTransferCore
import PodcastTransferFeature
import SwiftUI

/// All episodes, the destination, and each show.
struct SidebarView: View {
  @Bindable var window: WindowModel

  private var library: PodcastTransferViewModel { window.library }

  var body: some View {
    List(selection: $window.sidebarSelection) {
      Section("Library") {
        Label("All Episodes", systemImage: "square.stack")
          .badge(library.episodes.count)
          .tag(WindowModel.SidebarItem.allEpisodes)
      }
      Section("Destination") {
        if let destination = library.destination {
          DestinationRow(window: window, destination: destination)
            .tag(WindowModel.SidebarItem.destination)
        } else {
          Button {
            window.chooseDestinationButtonTapped()
          } label: {
            Label("Choose Folder…", systemImage: "plus")
              .foregroundStyle(.secondary)
          }
          .buttonStyle(.plain)
          .disabled(!window.canChooseDestination)
          .help("Choose the folder or device to copy episodes to (⇧⌘D)")
        }
      }
      if !library.shows.isEmpty {
        Section("Shows") {
          ForEach(library.shows) { show in
            Label {
              Text(show.title)
            } icon: {
              ArtworkView(source: ArtworkSource(show), size: 20)
            }
            .badge(show.episodeCount)
            .help(help(for: show))
            .tag(WindowModel.SidebarItem.show(show.id))
          }
        }
      }
    }
    .listStyle(.sidebar)
    .lineLimit(1)
  }

  private func help(for show: Show) -> String {
    guard let author = show.author, author != show.title else { return show.title }
    return String(localized: "\(show.title), by \(author)")
  }
}

/// The destination’s folder and the disk it’s on, with an Eject button like the Finder’s.
private struct DestinationRow: View {
  var window: WindowModel
  var destination: Destination

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var library: PodcastTransferViewModel { window.library }

  var body: some View {
    HStack(spacing: 6) {
      Label {
        VStack(alignment: .leading, spacing: 0) {
          Text(destination.name)
            .truncationMode(.middle)
          if let caption {
            Text(caption)
              .font(.caption)
              .foregroundStyle(.secondary)
              .contentTransition(.opacity)
          }
        }
      } icon: {
        icon
      }
      .help(destination.displayPath)
      Spacer(minLength: 0)
      if library.ejectableVolume != nil {
        Button {
          Task { await window.ejectButtonTapped() }
        } label: {
          Label("Eject “\(destination.deviceName)”", systemImage: "eject.fill")
            .labelStyle(.iconOnly)
            .imageScale(.small)
            .foregroundStyle(.secondary)
        }
        // On macOS 15, a borderless button here is black, even in dark mode.
        .buttonStyle(.plain)
        .disabled(!window.canEject)
        .help("Eject “\(destination.deviceName)” (⌘E)")
        .transition(.opacity)
      }
    }
    .badge(library.destinationEpisodes.count)
    .contextMenu {
      Button("Choose Another Folder…") { window.chooseDestinationButtonTapped() }
        .disabled(!window.canChooseDestination)
      Button("Show in Finder") { NSWorkspace.shared.open(destination.url) }
        .disabled(library.destinationStatus != .ready)
      if library.ejectableVolume != nil {
        Divider()
        Button("Eject “\(destination.deviceName)”") {
          Task { await window.ejectButtonTapped() }
        }
        .disabled(!window.canEject)
      }
    }
    .animation(.change(reducingMotion: reduceMotion), value: library.destinationStatus)
    .animation(.change(reducingMotion: reduceMotion), value: library.ejectableVolume)
  }

  private var caption: String? {
    if library.isEjecting { return String(localized: "Ejecting…") }
    if library.destinationStatus == .disconnected { return String(localized: "Not Connected") }
    return destination.volumeName == destination.name ? nil : destination.volumeName
  }

  private var icon: some View {
    ZStack {
      if library.isTransferring || library.isEjecting {
        ProgressView()
          .controlSize(.small)
          .transition(.opacity)
      } else {
        Image(systemName: symbolName)
          .contentTransition(reduceMotion ? .opacity : .symbolEffect(.replace))
          .transition(.opacity)
      }
    }
    // The spinner and the symbols are different heights, which would move the rows below.
    .frame(height: 16)
    .animation(.easeInOut(duration: 0.2), value: library.isTransferring)
    .animation(.easeInOut(duration: 0.2), value: library.isEjecting)
  }

  private var symbolName: String {
    switch library.destinationStatus {
    case .disconnected: "externaldrive.badge.xmark"
    case .failed: "externaldrive.badge.exclamationmark"
    case .loading, .notChosen, .ready: destination.volumeName == nil ? "folder" : "externaldrive"
    }
  }
}
