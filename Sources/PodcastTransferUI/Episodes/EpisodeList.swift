import PodcastTransferCore
import PodcastTransferFeature
import SwiftUI

/// Episodes with their artwork, newest first and grouped by show.
struct EpisodeList: View {
  @Bindable var window: WindowModel

  var body: some View {
    ScrollViewReader { proxy in
      List(selection: $window.selection) {
        ForEach(window.sections) { section in
          if window.show == nil {
            Section(section.title) { rows(section.episodes) }
          } else {
            rows(section.episodes)
          }
        }
      }
      .listStyle(.inset)
      .scrollContentBackground(.hidden)
      .onChange(of: window.scrollRequest, initial: true) { _, request in
        guard let request else { return }
        proxy.scrollTo(request.episode, anchor: .center)
      }
    }
    .modifier(EpisodeActions(window: window))
  }

  private func rows(_ episodes: [PodcastEpisode]) -> some View {
    ForEach(episodes) { episode in
      EpisodeRow(episode: episode, window: window)
    }
  }
}

struct EpisodeRow: View {
  var episode: PodcastEpisode
  var window: WindowModel

  var body: some View {
    HStack(spacing: 12) {
      ArtworkView(source: ArtworkSource(episode), size: 40)
      VStack(alignment: .leading, spacing: 2) {
        Text(episode.title)
          .fontWeight(.medium)
        Text(details)
          .font(.callout)
          .foregroundStyle(.secondary)
      }
      .lineLimit(1)
      Spacer(minLength: 8)
      EpisodeStatusView(episode: episode, window: window)
        .imageScale(.large)
    }
    .padding(.vertical, 4)
    .accessibilityElement(children: .combine)
  }

  private var details: String {
    [episode.dateText, episode.durationText, episode.sizeText].compactMap { $0 }
      .joined(separator: " · ")
  }
}
