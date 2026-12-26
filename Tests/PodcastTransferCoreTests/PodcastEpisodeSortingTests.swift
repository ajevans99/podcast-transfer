import PodcastTransferCore
import Testing

@Suite
struct PodcastEpisodeSortingTests {
  @Test
  func theNewestIsFirstAndPartsAreInOrder() {
    var undated = PodcastEpisode.sample("Undated")
    undated.createdAt = nil
    let episodes: [PodcastEpisode] = [
      undated,
      .sample("Part 10", daysAgo: 1),
      .sample("Older", daysAgo: 2),
      .sample("Part 9", daysAgo: 1),
      .sample("Newest"),
    ]
    #expect(
      episodes.newestFirst().map(\.title) == ["Newest", "Part 9", "Part 10", "Older", "Undated"]
    )
  }
}
