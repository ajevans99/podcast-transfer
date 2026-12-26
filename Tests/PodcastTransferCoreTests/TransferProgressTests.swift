import Foundation
import PodcastTransferCore
import Testing

@Suite
struct TransferProgressTests {
  private let destination = URL(fileURLWithPath: "/Volumes/Player")

  @Test
  func largeEpisodesCountForMore() {
    let small = PodcastEpisode.sample("Small", size: 100)
    let large = PodcastEpisode.sample("Large", size: 300)
    var progress = TransferProgress(episodes: [small, large])

    progress.apply(.started(small.id))
    progress.apply(.finished(small.id, .copied))
    #expect(progress.fraction == 0.25)

    progress.apply(.started(large.id))
    progress.apply(.wrote(large.id, bytes: 150))
    #expect(progress.current == large)
    #expect(progress.currentFraction == 0.5)
    #expect(progress.fraction == 0.625)

    progress.apply(.finished(large.id, .failed("Read error")))
    #expect(progress.fraction == 1)
    #expect(progress.completed == 2)
  }

  @Test
  func episodesOfUnknownSizeStillCount() {
    let first = PodcastEpisode.sample("First", size: 0)
    let second = PodcastEpisode.sample("Second", size: 0)
    var progress = TransferProgress(episodes: [first, second])

    progress.apply(.started(first.id))
    progress.apply(.wrote(first.id, bytes: 1_000))
    #expect(progress.currentFraction == 0)

    progress.apply(.finished(first.id, .copied))
    #expect(progress.fraction == 0.5)
  }

  @Test
  func outcomeCountsResultsAndListsFailuresInOrder() {
    let episodes = ["A", "B", "C", "D"].map { PodcastEpisode.sample($0) }
    var progress = TransferProgress(episodes: episodes)
    let results: [TransferResult] = [.failed("First"), .copied, .skipped, .failed("Last")]
    for (episode, result) in zip(episodes, results) {
      progress.apply(.finished(episode.id, result))
    }

    #expect(
      progress.outcome(destination: destination)
        == TransferOutcome(
          destination: destination,
          copied: 1,
          skipped: 1,
          failed: [
            TransferFailure(source: episodes[0].fileURL, reason: "First"),
            TransferFailure(source: episodes[3].fileURL, reason: "Last"),
          ]
        )
    )
  }
}
