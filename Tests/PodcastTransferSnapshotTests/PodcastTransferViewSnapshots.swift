import AppKit
import Dependencies
import DependenciesTestSupport
import PodcastTransferCore
import PodcastTransferFeature
import SnapshotTesting
import SwiftUI
import Testing

@testable import PodcastTransferApp
@testable import PodcastTransferUI

/// Views in light and in dark mode. The sidebar, Jump To and the welcome screen aren’t here, because
/// their materials can’t be drawn offscreen.
///
/// To record: `SNAPSHOT_TESTING_RECORD=all make test`
@MainActor
@Suite(.dependencies, .serialized)
struct PodcastTransferViewSnapshots {
  /// How long a transfer’s result takes to appear and stop moving.
  private static let bounce = Duration.seconds(2)

  // MARK: Episodes

  @Test
  func list() async throws {
    let window = await makeWindow {
      $0.transferClient = .finishing([.copied, .skipped, .failed("The download is incomplete.")])
      $0.destinationClient.transferredFiles = { episodes, destination in
        Dictionary(uniqueKeysWithValues: episodes.prefix(2).map { ($0.id, destination) })
      }
    }
    try await window.library.setDestination(Sample.player)
    await window.library.transfer(Array(Sample.episodes.prefix(3)))
    window.selection = [Sample.episodes[1].id]
    try await assertSnapshots(
      of: EpisodesView(window: window) {},
      width: 720,
      height: 460,
      after: Self.bounce
    )
  }

  @Test
  func table() async throws {
    let window = await makeWindow {
      $0.destinationClient.transferredFiles = { episodes, destination in
        [episodes[0].id: destination]
      }
    }
    try await window.library.setDestination(Sample.player)
    window.presentation = .table
    window.selection = [Sample.episodes[1].id, Sample.episodes[2].id]
    try await assertSnapshots(of: EpisodesView(window: window) {}, width: 720, height: 260)
  }

  @Test
  func noEpisodes() async throws {
    let empty = await makeWindow { $0.podcastLibrary = PodcastLibraryClient { [] } }
    try await assertUnavailable(empty, named: "library")

    let unreadable = await makeWindow {
      $0.podcastLibrary = PodcastLibraryClient { throw SomeError() }
    }
    try await assertUnavailable(unreadable, named: "unreadable-library")

    let search = await makeWindow()
    search.searchText = "volcano"
    try await assertUnavailable(search, named: "search")
  }

  @Test
  func noDestinationEpisodes() async throws {
    let empty = await makeWindow()
    try await empty.library.setDestination(Sample.player)
    empty.sidebarSelection = .destination
    try await assertUnavailable(empty, named: "empty")

    let disconnected = await makeWindow { $0.volumeClient.isConnected = { _ in false } }
    try await disconnected.library.setDestination(Sample.player)
    disconnected.sidebarSelection = .destination
    try await assertUnavailable(disconnected, named: "disconnected")

    let unreadable = await makeWindow {
      $0.destinationClient.listEpisodes = { _ in throw SomeError() }
    }
    try await unreadable.library.setDestination(Sample.player)
    unreadable.sidebarSelection = .destination
    try await assertUnavailable(unreadable, named: "unreadable")
  }

  private func assertUnavailable(
    _ window: WindowModel,
    named name: String,
    testName: String = #function
  ) async throws {
    try await assertSnapshots(
      of: EpisodesView(window: window) {},
      named: name,
      width: 520,
      height: 280,
      testName: testName
    )
  }

  // MARK: Inspector

  @Test
  func inspector() async throws {
    let window = await makeWindow {
      $0.transferClient = .finishing([.failed("The download is incomplete.")])
      $0.destinationClient.listEpisodes = { _ in Array(Sample.episodes.prefix(2)) }
    }
    try await window.library.setDestination(Sample.player)
    try await assertInspector(window, named: "nothing")

    await window.library.transfer([Sample.episodes[0]])
    window.selection = [Sample.episodes[0].id]
    try await assertInspector(window, named: "episode")

    window.selection = Set(window.visibleEpisodes.map(\.id))
    try await assertInspector(window, named: "episodes")

    window.sidebarSelection = .destination
    try await assertInspector(window, named: "destination")
  }

  private func assertInspector(
    _ window: WindowModel,
    named name: String,
    testName: String = #function
  ) async throws {
    try await assertSnapshots(
      of: InspectorView(window: window),
      named: name,
      width: 300,
      height: 700,
      testName: testName
    )
  }

  // MARK: Status bar

  @Test
  func statusBar() async throws {
    let window = await makeWindow()
    try await window.library.setDestination(Sample.player)
    try await assertStatusBar(window, named: "idle")

    let copied = await makeWindow { $0.transferClient = .finishing([.copied, .copied, .skipped]) }
    try await copied.library.setDestination(Sample.player)
    await copied.library.transfer(Array(Sample.episodes.prefix(3)))
    try await assertStatusBar(copied, named: "copied")

    let disconnected = await makeWindow {
      $0.transferClient = TransferClient { _, destination in
        .finished(throwing: DestinationDisconnected(destination: Destination(destination)))
      }
    }
    try await disconnected.library.setDestination(Sample.player)
    await disconnected.library.transfer(Sample.episodes)
    try await assertStatusBar(disconnected, named: "disconnected")
  }

  @Test
  func statusBarDuringATransfer() async throws {
    let (events, transfer) = AsyncThrowingStream.makeStream(of: TransferEvent.self)
    let window = await makeWindow { $0.transferClient = TransferClient { _, _ in events } }
    try await window.library.setDestination(Sample.player)
    let task = Task { await window.library.transfer(Sample.episodes) }
    transfer.yield(.started(Sample.episodes[0].id))
    transfer.yield(.finished(Sample.episodes[0].id, .copied))
    transfer.yield(.started(Sample.episodes[1].id))
    transfer.yield(.wrote(Sample.episodes[1].id, bytes: Sample.episodes[1].fileSize / 2))
    try await assertStatusBar(window)
    transfer.finish()
    await task.value
  }

  private func assertStatusBar(
    _ window: WindowModel,
    named name: String? = nil,
    testName: String = #function
  ) async throws {
    try await assertSnapshots(
      of: StatusBar(window: window),
      named: name,
      width: 760,
      height: 26,
      after: Self.bounce,
      testName: testName
    )
  }

  @Test
  func failures() async throws {
    let view = FailureList(
      failures: [
        TransferFailure(
          source: Sample.episodes[0].fileURL,
          reason: "Couldn’t extract the audio: the download is incomplete."
        ),
        TransferFailure(
          source: URL(fileURLWithPath: "/Podcasts/Deleted.mp3"),
          reason: "The file doesn’t exist."
        ),
      ],
      episodes: Sample.episodes
    )
    // The status bar’s style, which its popover starts with.
    let inStatusBar = view.font(.caption).foregroundStyle(.secondary).lineLimit(1)
    try await assertSnapshots(of: inStatusBar, width: 340, height: 160)
  }

  // MARK: About

  @Test
  func aboutPanelCredits() async throws {
    let credits = AboutPanel.credits(
      for: AboutInfo(
        bundleDisplayName: "Podcast Transfer",
        version: "1.2.3",
        buildNumber: "456",
        tagline: "Transfer your Apple Podcasts downloads to any folder.",
        author: "Austin Evans",
        homepageURL: URL(string: "https://example.com"),
        supportLinks: AboutInfo.preview.supportLinks,
        dataAccessNote: "It reads your downloads and nothing else.",
        gitSHA: "abcdef1",
        gitTag: "v1.2.3",
        buildIdentifier: "v1.2.3",
        acknowledgements: AboutInfo.Acknowledgement.all
      )
    )
    try await assertSnapshots(of: AttributedText(text: credits), width: 340, height: 740)
  }

  // MARK: Helpers

  /// A window on a library with the sample episodes.
  private func makeWindow(
    _ prepare: (inout DependencyValues) -> Void = { _ in }
  ) async -> WindowModel {
    await withDependencies {
      $0.podcastLibrary = PodcastLibraryClient { Sample.episodes }
      $0.destinationClient = .preview
      $0.volumeClient = .preview
      prepare(&$0)
    } operation: {
      let library = PodcastTransferViewModel()
      await library.refresh()
      return WindowModel(library: library)
    }
  }

  private func assertSnapshots(
    of view: some View,
    named name: String? = nil,
    width: CGFloat,
    height: CGFloat,
    after delay: Duration = .milliseconds(500),
    fileID: StaticString = #fileID,
    filePath: StaticString = #filePath,
    testName: String = #function,
    line: UInt = #line,
    column: UInt = #column
  ) async throws {
    for (mode, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
      let host = NSHostingView(
        rootView:
          view
          .frame(width: width, height: height)
          .background(Color(nsColor: .windowBackgroundColor))
          .environment(\.artworkLoader, ArtworkLoader(samples: Sample.artwork))
          .tint(Color(nsColor: .systemOrange))
      )
      let size = CGSize(width: width, height: height)
      host.frame = CGRect(origin: .zero, size: size)
      // Lists and tables fill in their rows once they’re in a window that has been drawn, and
      // what just changed fades in.
      let window = NSWindow(
        contentRect: host.frame,
        styleMask: .borderless,
        backing: .buffered,
        defer: false
      )
      window.isReleasedWhenClosed = false
      window.appearance = NSAppearance(named: appearance)
      window.contentView = host
      window.layoutIfNeeded()
      window.displayIfNeeded()
      try await Task.sleep(for: delay)

      assertSnapshot(
        of: host,
        // Every pixel, or a small symbol could go missing from a large view unnoticed.
        as: .image(perceptualPrecision: 0.98),
        named: [name, mode].compactMap { $0 }.joined(separator: "-"),
        fileID: fileID,
        file: filePath,
        testName: testName,
        line: line,
        column: column
      )
    }
  }
}

private struct AttributedText: NSViewRepresentable {
  var text: NSAttributedString

  func makeNSView(context: Context) -> NSTextView {
    let view = NSTextView()
    view.textStorage?.setAttributedString(text)
    view.drawsBackground = false
    return view
  }

  func updateNSView(_ view: NSTextView, context: Context) {}
}

private struct SomeError: LocalizedError {
  var errorDescription: String? { "You don’t have permission to view it." }
}

extension TransferClient {
  /// Ends each episode with one of the results, in order.
  fileprivate static func finishing(_ results: [TransferResult]) -> Self {
    Self { episodes, _ in
      AsyncThrowingStream { continuation in
        for (episode, result) in zip(episodes, results) {
          continuation.yield(.started(episode.id))
          continuation.yield(.finished(episode.id, result))
        }
        continuation.finish()
      }
    }
  }
}

@MainActor
private enum Sample {
  nonisolated static let player = URL(fileURLWithPath: "/Volumes/MP3 Player/podcasts")

  nonisolated static let episodes = [
    episode("Breathe Every Third Stroke", "Lane Four", minutes: 24, day: 22),
    episode("Forty Miles of Fog", "Night Ferry", minutes: 41, day: 20),
    episode(
      "The Harbor Master’s Very Long and Winding Answer to a Simple Question",
      "Night Ferry",
      minutes: 75,
      day: 14
    ),
    episode("Open Water for Nervous Swimmers", "Lane Four", minutes: 32, day: 10),
    episode("The Telescope on the Quiet Side", "Orbit Weekly", minutes: 42, day: 3),
  ]

  static let artwork: [URL: NSImage] = [
    artworkURL("Lane Four"): image(.systemTeal, symbol: "figure.pool.swim"),
    artworkURL("Night Ferry"): image(.systemIndigo, symbol: "ferry.fill"),
    artworkURL("Orbit Weekly"): image(.systemPurple, symbol: "moon.stars.fill"),
  ]

  nonisolated private static func episode(
    _ title: String,
    _ show: String,
    minutes: Double,
    day: Double
  ) -> PodcastEpisode {
    PodcastEpisode(
      title: title,
      podcastTitle: show,
      author: "Harbor Audio",
      duration: minutes * 60 + 6,
      fileURL: URL(fileURLWithPath: "/Podcasts/\(title).mp3"),
      fileSize: Int64(minutes * 960_000),
      createdAt: Date(timeIntervalSince1970: 1_796_126_400 + day * 86_400),
      artworkURL: artworkURL(show)
    )
  }

  nonisolated private static func artworkURL(_ show: String) -> URL {
    URL(fileURLWithPath: "/Artwork/\(show).png")
  }

  private static func image(_ color: NSColor, symbol: String) -> NSImage {
    NSImage(size: NSSize(width: 176, height: 176), flipped: false) { bounds in
      color.setFill()
      bounds.fill()
      let configuration = NSImage.SymbolConfiguration(pointSize: 72, weight: .semibold)
        .applying(.init(paletteColors: [.white]))
      let symbol = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
        .withSymbolConfiguration(configuration)
      if let symbol {
        let origin = NSPoint(
          x: bounds.midX - symbol.size.width / 2,
          y: bounds.midY - symbol.size.height / 2
        )
        symbol.draw(at: origin, from: .zero, operation: .sourceOver, fraction: 1)
      }
      return true
    }
  }
}
