import PodcastTransferCore
import PodcastTransferFeature
import SwiftUI

/// Along the bottom of the episodes: how many there are, and how a transfer is going or went.
struct StatusBar: View {
  var window: WindowModel

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    HStack(spacing: 14) {
      if let count = window.countText {
        Text(count)
          .contentTransition(.numericText())
      }
      if let size = window.sizeText {
        Text(size)
          .contentTransition(.numericText())
      }
      if let error = window.library.libraryError, !window.library.episodes.isEmpty {
        Label("Couldn’t refresh", systemImage: "exclamationmark.triangle")
          .help(error)
          .transition(.appearing(reducingMotion: reduceMotion))
      }
      Spacer(minLength: 8)
      TransferStatus(window: window)
    }
    .font(.caption)
    .foregroundStyle(.secondary)
    .monospacedDigit()
    .lineLimit(1)
    .padding(.horizontal, 12)
    .frame(height: 26)
    .background(.bar)
    .overlay(alignment: .top) { VStack(spacing: 0) { Divider() } }
    .animation(.change(reducingMotion: reduceMotion), value: window.countText)
    .animation(.change(reducingMotion: reduceMotion), value: window.library.libraryError)
  }
}

/// A transfer’s progress, then its result, which stays until the next transfer or refresh.
private struct TransferStatus: View {
  var window: WindowModel

  @State private var showsFailures = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    HStack(spacing: 8) {
      switch window.library.transferState {
      case .idle:
        EmptyView()
      case .inProgress(let progress):
        progressItems(progress)
          .transition(appearing)
      case .finished(let outcome):
        resultItems(outcome)
          .transition(appearing)
      case .failed(let reason):
        Label(reason, systemImage: "exclamationmark.triangle.fill")
          .foregroundStyle(.red)
          .bounceOnAppear()
          .help(reason)
          .transition(appearing)
      }
    }
    .animation(.change(reducingMotion: reduceMotion), value: phase)
  }

  @ViewBuilder private func progressItems(_ progress: TransferProgress) -> some View {
    if let current = progress.current {
      Text(current.title)
        .truncationMode(.middle)
        .frame(maxWidth: 260, alignment: .trailing)
    }
    ProgressView(value: progress.fraction)
      .frame(width: 80)
      .animation(.linear(duration: 0.1), value: progress.fraction)
    Text("Copying \(min(progress.completed + 1, progress.total)) of \(progress.total)")
      .fixedSize()
  }

  @ViewBuilder private func resultItems(_ outcome: TransferOutcome) -> some View {
    if let text = outcome.transferredText {
      Label(text, systemImage: "checkmark.circle")
        .bounceOnAppear()
      if window.library.destinationStatus == .ready {
        LinkButton(title: String(localized: "Show in Finder")) {
          NSWorkspace.shared.open(outcome.destination)
        }
      }
    }
    if let text = outcome.failedText {
      Label(text, systemImage: "exclamationmark.triangle.fill")
        .foregroundStyle(.red)
        .bounceOnAppear()
        .padding(.leading, 6)
      LinkButton(title: String(localized: "Show Why")) { showsFailures = true }
        .popover(isPresented: $showsFailures, arrowEdge: .top) {
          FailureList(failures: outcome.failed, episodes: window.library.episodes)
        }
    }
  }

  private var appearing: AnyTransition { .appearing(reducingMotion: reduceMotion) }

  /// What to animate changes of. A transfer’s own progress moves its bar.
  private var phase: Int {
    switch window.library.transferState {
    case .idle: 0
    case .inProgress: 1
    case .finished: 2
    case .failed: 3
    }
  }
}

/// A link in the app’s color, which the bar’s gray would otherwise replace.
private struct LinkButton: View {
  var title: String
  var action: () -> Void

  var body: some View {
    Button(action: action) {
      Text(title).foregroundStyle(.tint)
    }
    .buttonStyle(.link)
    .fixedSize()
  }
}

/// The episodes that couldn’t be copied, and why.
struct FailureList: View {
  var failures: [TransferFailure]
  var episodes: [PodcastEpisode]

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        ForEach(failures) { failure in
          VStack(alignment: .leading, spacing: 2) {
            Text(title(of: failure))
              .fontWeight(.medium)
            Text(failure.reason)
              .font(.callout)
              .foregroundStyle(.secondary)
          }
          .fixedSize(horizontal: false, vertical: true)
          .textSelection(.enabled)
        }
      }
      .padding(16)
      .frame(width: 340, alignment: .leading)
    }
    // A popover takes these from the status bar.
    .font(.body)
    .foregroundStyle(.primary)
    .lineLimit(nil)
    .frame(maxHeight: 320)
    .fixedSize(horizontal: false, vertical: true)
  }

  private func title(of failure: TransferFailure) -> String {
    episodes.first { $0.fileURL == failure.source }?.title ?? failure.source.lastPathComponent
  }
}
