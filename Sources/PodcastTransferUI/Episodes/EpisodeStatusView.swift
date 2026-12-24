import PodcastTransferCore
import PodcastTransferFeature
import SwiftUI

/// Whether an episode is at the destination, or how far a transfer of it has got. It looks that up
/// itself, so a transfer’s progress redraws these and not every row.
struct EpisodeStatusView: View {
  var episode: PodcastEpisode
  var window: WindowModel

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.backgroundProminence) private var backgroundProminence

  var body: some View {
    let status = window.item == .destination ? nil : window.library.status(of: episode)
    ZStack {
      switch status {
      case nil:
        EmptyView()
      case .waiting:
        Image(systemName: "clock")
          .foregroundStyle(.tertiary)
          .help("Waiting to be copied")
          .accessibilityLabel("Waiting")
          .transition(appearing)
      case .copying(let fraction):
        // How much of a package is extracted isn’t known until it’s done.
        ProgressView(value: episode.isPackage ? nil : fraction)
          .progressViewStyle(.circular)
          .controlSize(.small)
          .help("Copying")
          .transition(appearing)
      case .transferred:
        Image(systemName: "externaldrive.fill.badge.checkmark")
          .foregroundStyle(.secondary)
          .help("Already in “\(window.library.destination?.name ?? "")”")
          .accessibilityLabel("Transferred")
          .transition(appearing)
      case .failed(let reason):
        Image(systemName: "exclamationmark.triangle.fill")
          .foregroundStyle(isSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(.red))
          .help(reason)
          .accessibilityLabel("Couldn’t be copied: \(reason)")
          .transition(appearing)
      }
    }
    .frame(width: 24)
    .animation(.change(reducingMotion: reduceMotion), value: kind(of: status))
  }

  /// White on the selection’s color, where red would be hard to see.
  private var isSelected: Bool { backgroundProminence == .increased }

  private var appearing: AnyTransition { .appearing(reducingMotion: reduceMotion) }

  /// What to animate changes of. Progress moves the ring by itself.
  private func kind(of status: EpisodeStatus?) -> Int {
    switch status {
    case nil: 0
    case .waiting: 1
    case .copying: 2
    case .transferred: 3
    case .failed: 4
    }
  }
}
