import Foundation
import PodcastTransferCore
import Testing

@Suite
struct DestinationClientTests {
  @Test
  func destinationClientListsAudioFilesSorted() async throws {
    let destination = try makeTempDirectory()
    defer { try? FileManager.default.removeItem(at: destination) }

    let showA = destination.appendingPathComponent("Show A")
    let showB = destination.appendingPathComponent("Show B")
    try FileManager.default.createDirectory(at: showA, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: showB, withIntermediateDirectories: true)

    try writeTempFile(at: showA.appendingPathComponent("Alpha.m4a"))
    try writeTempFile(at: showA.appendingPathComponent("Delta.mp3"))
    try writeTempFile(at: showB.appendingPathComponent("Bravo.aac"))
    try writeTempFile(at: showB.appendingPathComponent("Ignore.txt"))

    let client = DestinationClient.live(fileManager: .default)
    let episodes = try await client.listEpisodes(destination)

    let titles = episodes.map { "\($0.podcastTitle)|\($0.title)" }
    #expect(titles == ["Show A|Alpha", "Show A|Delta", "Show B|Bravo"])
  }

  @Test
  func destinationClientDeletesEpisode() async throws {
    let destination = try makeTempDirectory()
    defer { try? FileManager.default.removeItem(at: destination) }

    let fileURL = destination.appendingPathComponent("DeleteMe.m4a")
    try writeTempFile(at: fileURL)

    let client = DestinationClient.live(fileManager: .default)
    try await client.deleteEpisode(fileURL)

    #expect(FileManager.default.fileExists(atPath: fileURL.path) == false)
  }

  @Test
  func destinationClientFindsWhatATransferWouldSkip() async throws {
    let directory = try makeTempDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let destination = directory.appendingPathComponent("destination")
    let copied = PodcastEpisode.sample(
      "Part 1/2: Why?",
      at: directory.appendingPathComponent("1.mp3")
    )
    let new = PodcastEpisode.sample("Part 2", at: directory.appendingPathComponent("2.mp3"))
    try writeTempFile(at: copied.fileURL)
    _ = try await TransferClient.live().outcome(of: [copied], at: destination)

    let files = await DestinationClient.live().transferredFiles([copied, new], destination)

    #expect(files == [copied.id: copied.transferredFileURL(in: destination)])
  }

  @Test
  func destinationClientSaysWhenAFolderCannotBeRead() async throws {
    let destination = try makeTempDirectory()
    let files = FileManager.default
    try files.setAttributes([.posixPermissions: 0], ofItemAtPath: destination.path)
    defer {
      try? files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: destination.path)
      try? files.removeItem(at: destination)
    }

    await #expect(throws: CocoaError.self) {
      try await DestinationClient.live().listEpisodes(destination)
    }
  }
}
