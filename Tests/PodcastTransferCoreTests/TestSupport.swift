import Foundation
import PodcastTransferCore

func makeTempDirectory() throws -> URL {
  let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
  return url
}

func writeTempFile(at url: URL) throws {
  try FileManager.default.createDirectory(
    at: url.deletingLastPathComponent(),
    withIntermediateDirectories: true
  )
  try Data("demo".utf8).write(to: url)
}

extension PodcastEpisode {
  static func sample(
    _ title: String,
    from show: String = "Sample Show",
    at fileURL: URL? = nil,
    size: Int64 = 100,
    duration: TimeInterval? = nil,
    daysAgo: Double = 0
  ) -> Self {
    Self(
      title: title,
      podcastTitle: show,
      duration: duration,
      fileURL: fileURL ?? URL(fileURLWithPath: "/Podcasts/\(show)/\(title).mp3"),
      fileSize: size,
      createdAt: Date(timeIntervalSince1970: 1_800_000_000 - daysAgo * 86_400)
    )
  }
}

extension TransferClient {
  /// Transfers episodes and waits for how it went.
  func outcome(of episodes: [PodcastEpisode], at destination: URL) async throws -> TransferOutcome {
    var progress = TransferProgress(episodes: episodes)
    for try await event in transfer(episodes, destination) { progress.apply(event) }
    return progress.outcome(destination: destination)
  }
}
