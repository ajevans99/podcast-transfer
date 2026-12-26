import PodcastTransferCore
import PodcastTransferFeature
import SwiftUI

/// Details of the selected episodes. Without a selection, of the destination when it’s showing.
struct InspectorView: View {
  var window: WindowModel

  var body: some View {
    let episodes = window.selectedEpisodes
    Group {
      if let episode = episodes.first, episodes.count == 1 {
        EpisodeInspector(
          episode: episode,
          status: window.item == .destination ? nil : window.library.status(of: episode),
          destination: window.item == .destination ? nil : window.library.destination
        )
        .id(episode.id)
      } else if episodes.count > 1 {
        SelectionInspector(episodes: episodes)
      } else if window.item == .destination, let destination = window.library.destination {
        DestinationInspector(window: window, destination: destination)
      } else {
        ContentUnavailableView(
          "No Selection",
          systemImage: "waveform",
          description: Text("Select an episode to see its details.")
        )
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .transition(.opacity)
    .animation(.easeInOut(duration: 0.15), value: episodes.map(\.id))
  }
}

private struct EpisodeInspector: View {
  var episode: PodcastEpisode
  var status: EpisodeStatus?
  var destination: Destination?

  var body: some View {
    Form {
      Section {
        if let author = episode.author, author != episode.podcastTitle {
          LabeledContent("Author", value: author)
        }
        if let date = episode.dateText { LabeledContent("Date", value: date) }
        if let length = episode.lengthText { LabeledContent("Length", value: length) }
        LabeledContent("Size", value: episode.sizeText)
      } header: {
        InspectorHeader {
          ArtworkView(source: ArtworkSource(episode), size: 176, quality: .full)
        } title: {
          Text(episode.title)
        } subtitle: {
          Text(episode.podcastTitle)
        }
      }
      if let destination { TransferSection(status: status, destination: destination) }
      Section("File") {
        LabeledContent("Kind", value: episode.kindText)
        LabeledContent("Name") {
          Text(episode.fileURL.lastPathComponent)
            .truncationMode(.middle)
            .lineLimit(2)
            .textSelection(.enabled)
        }
        Button("Show in Finder") {
          NSWorkspace.shared.activateFileViewerSelecting([episode.fileURL])
        }
      }
    }
    .formStyle(.grouped)
  }
}

/// Artwork over a title, above the details.
private struct InspectorHeader<Artwork: View, Title: View, Subtitle: View>: View {
  @ViewBuilder var artwork: Artwork
  @ViewBuilder var title: Title
  @ViewBuilder var subtitle: Subtitle

  var body: some View {
    VStack(spacing: 14) {
      artwork
      VStack(spacing: 4) {
        title
          .font(.headline)
          .foregroundStyle(.primary)
        subtitle
          .font(.body)
          .foregroundStyle(.secondary)
      }
      .multilineTextAlignment(.center)
      .textSelection(.enabled)
      .fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: .infinity)
    .padding(.bottom, 10)
  }
}

private struct TransferSection: View {
  var status: EpisodeStatus?
  var destination: Destination

  var body: some View {
    Section("Destination") {
      LabeledContent(destination.name) {
        switch status {
        case nil: Text("Not Transferred")
        case .waiting: Text("Waiting")
        case .copying(0): Text("Copying")
        case .copying(let fraction): Text(fraction, format: .percent.precision(.fractionLength(0)))
        case .transferred: Label("Transferred", systemImage: "checkmark")
        case .failed:
          Label("Couldn’t Copy", systemImage: "exclamationmark.triangle.fill")
            .foregroundStyle(.red)
        }
      }
      .monospacedDigit()
      if case .failed(let reason) = status {
        Text(reason)
          .font(.callout)
          .foregroundStyle(.secondary)
          .textSelection(.enabled)
      }
    }
  }
}

private struct SelectionInspector: View {
  var episodes: [PodcastEpisode]

  var body: some View {
    let shows = Set(episodes.map(\.podcastTitle))
    Form {
      Section {
        if let length = PodcastEpisode.lengthText(of: episodes) {
          LabeledContent("Length", value: length)
        }
        LabeledContent(
          "Size",
          value: episodes.reduce(0) { $0 + $1.fileSize }.formatted(.byteCount(style: .file))
        )
      } header: {
        InspectorHeader {
          covers
        } title: {
          Text(WindowModel.count(episodes.count, "Episode"))
            .contentTransition(.numericText())
        } subtitle: {
          Text(shows.count == 1 ? shows.first ?? "" : WindowModel.count(shows.count, "show"))
        }
      }
    }
    .formStyle(.grouped)
  }

  /// The first few shows’ artwork, fanned out.
  private var covers: some View {
    var shows: [PodcastEpisode] = []
    for episode in episodes
    where !shows.contains(where: { $0.podcastTitle == episode.podcastTitle }) {
      shows.append(episode)
      if shows.count == 3 { break }
    }
    let middle = Double(shows.count - 1) / 2
    return ZStack {
      ForEach(Array(shows.enumerated().reversed()), id: \.element.id) { index, episode in
        ArtworkView(source: ArtworkSource(episode), size: 112, quality: .full)
          .rotationEffect(.degrees((Double(index) - middle) * 8))
          .offset(x: (Double(index) - middle) * 34)
      }
    }
    .frame(height: 140)
  }
}

private struct DestinationInspector: View {
  var window: WindowModel
  var destination: Destination

  private var library: PodcastTransferViewModel { window.library }

  var body: some View {
    Form {
      Section("Destination") {
        LabeledContent("Folder", value: destination.name)
        if let volume = destination.volumeName, volume != destination.name {
          LabeledContent("Disk", value: volume)
        }
        LabeledContent("Path") {
          Text(destination.displayPath)
            .textSelection(.enabled)
        }
        if library.destinationStatus == .ready {
          LabeledContent("Episodes", value: library.destinationEpisodes.count.formatted())
          LabeledContent(
            "Size",
            value: library.destinationEpisodes.reduce(0) { $0 + $1.fileSize }
              .formatted(.byteCount(style: .file))
          )
        }
      }
      Section {
        Button("Choose Another Folder…") { window.chooseDestinationButtonTapped() }
          .disabled(!window.canChooseDestination)
        Button("Show in Finder") { NSWorkspace.shared.open(destination.url) }
          .disabled(library.destinationStatus != .ready)
      }
    }
    .formStyle(.grouped)
  }
}
