import PodcastTransferCore
import PodcastTransferFeature
import SwiftUI

/// Episodes in columns that sort. A table shares any change in its width equally between the columns
/// that can change theirs, so only the ones with names can, and the show’s doesn’t by much.
struct EpisodeTable: View {
  @Bindable var window: WindowModel

  var body: some View {
    ScrollViewReader { proxy in
      Table(
        window.visibleEpisodes.sorted(using: window.sortOrder),
        selection: $window.selection,
        sortOrder: $window.sortOrder
      ) {
        TableColumn("Title", value: \.title) { episode in
          HStack(spacing: 8) {
            ArtworkView(source: ArtworkSource(episode), size: 20)
            Text(episode.title)
          }
        }
        .width(min: 120, ideal: 120)

        TableColumn("Show", value: \.podcastTitle)
          .width(min: 120, ideal: 120, max: 180)

        TableColumn("Date", value: \.createdAtSortable) { episode in
          OptionalText(episode.dateText)
        }
        .width(90)

        TableColumn("Length", value: \.durationSortable) { episode in
          OptionalText(episode.lengthText)
        }
        .width(54)

        TableColumn("Size", value: \.fileSize) { episode in
          Text(episode.sizeText)
            .monospacedDigit()
        }
        .width(60)

        TableColumn("") { episode in
          EpisodeStatusView(episode: episode, window: window)
        }
        .width(24)
      }
      .tableStyle(.inset(alternatesRowBackgrounds: false))
      .scrollContentBackground(.hidden)
      .lineLimit(1)
      .onChange(of: window.scrollRequest, initial: true) { _, request in
        guard let request else { return }
        proxy.scrollTo(request.episode, anchor: .center)
      }
    }
    .modifier(EpisodeActions(window: window))
  }
}

/// A value, or a dash for one that isn’t known.
private struct OptionalText: View {
  var text: String?

  init(_ text: String?) { self.text = text }

  var body: some View {
    if let text {
      Text(text)
        .monospacedDigit()
    } else {
      Text("–")
        .foregroundStyle(.tertiary)
        .accessibilityLabel("Unknown")
    }
  }
}
