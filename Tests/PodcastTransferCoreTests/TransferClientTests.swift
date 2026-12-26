import Foundation
import PodcastTransferCore
import Testing

@Suite
struct TransferClientTests {
  @Test
  func transferCopiesAndSanitizesFilename() async throws {
    let destination = try makeTempDirectory()
    defer { try? FileManager.default.removeItem(at: destination) }

    let sourceDir = try makeTempDirectory()
    defer { try? FileManager.default.removeItem(at: sourceDir) }

    let sourceURL = sourceDir.appendingPathComponent("source.m4a")
    try writeTempFile(at: sourceURL)

    let episode = PodcastEpisode(
      title: "Weird / Title:Name?*",
      podcastTitle: "My Show",
      author: nil,
      duration: nil,
      fileURL: sourceURL,
      fileSize: 12,
      createdAt: nil
    )

    let client = TransferClient.live(fileManager: .default)
    let outcome = try await client.outcome(of: [episode], at: destination)

    #expect(outcome.copied == 1)
    #expect(outcome.skipped == 0)
    #expect(outcome.failed.isEmpty)

    let showDirectory = destination.appendingPathComponent("My Show")
    let contents = try FileManager.default.contentsOfDirectory(
      at: showDirectory,
      includingPropertiesForKeys: nil
    )
    #expect(contents.count == 1)

    let filename = contents[0].lastPathComponent
    #expect(filename.hasSuffix(".m4a"))

    let invalidCharacters = CharacterSet(charactersIn: "/\\:?*\"<>|")
    #expect(filename.rangeOfCharacter(from: invalidCharacters) == nil)
  }

  @Test
  func transferSkipsExistingFile() async throws {
    let destination = try makeTempDirectory()
    defer { try? FileManager.default.removeItem(at: destination) }

    let sourceDir = try makeTempDirectory()
    defer { try? FileManager.default.removeItem(at: sourceDir) }

    let sourceURL = sourceDir.appendingPathComponent("simple.m4a")
    try writeTempFile(at: sourceURL)

    let showDirectory = destination.appendingPathComponent("Simple Show")
    try FileManager.default.createDirectory(at: showDirectory, withIntermediateDirectories: true)
    let existing = showDirectory.appendingPathComponent("Simple Episode.m4a")
    try writeTempFile(at: existing)

    let episode = PodcastEpisode(
      title: "Simple Episode",
      podcastTitle: "Simple Show",
      author: nil,
      duration: nil,
      fileURL: sourceURL,
      fileSize: 8,
      createdAt: nil
    )

    let client = TransferClient.live(fileManager: .default)
    let outcome = try await client.outcome(of: [episode], at: destination)

    #expect(outcome.copied == 0)
    #expect(outcome.skipped == 1)
    #expect(outcome.failed.isEmpty)
  }

  @Test
  func transferFallsBackToFileNameWhenTitleEmpty() async throws {
    let destination = try makeTempDirectory()
    defer { try? FileManager.default.removeItem(at: destination) }

    let sourceDir = try makeTempDirectory()
    defer { try? FileManager.default.removeItem(at: sourceDir) }

    let sourceURL = sourceDir.appendingPathComponent("fallback.m4a")
    try writeTempFile(at: sourceURL)

    let episode = PodcastEpisode(
      title: "   ",
      podcastTitle: "Fallback Show",
      author: nil,
      duration: nil,
      fileURL: sourceURL,
      fileSize: 16,
      createdAt: nil
    )

    let client = TransferClient.live(fileManager: .default)
    let outcome = try await client.outcome(of: [episode], at: destination)

    #expect(outcome.copied == 1)
    #expect(outcome.failed.isEmpty)

    let showDirectory = destination.appendingPathComponent("Fallback Show")
    let contents = try FileManager.default.contentsOfDirectory(
      at: showDirectory,
      includingPropertiesForKeys: nil
    )
    let filename = contents.first?.lastPathComponent
    #expect(filename == "fallback.m4a")
  }

  @Test
  func transferReportsEachEpisodeAndGoesOnAfterAFailure() async throws {
    let directory = try makeTempDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let destination = directory.appendingPathComponent("destination")

    let missing = PodcastEpisode.sample("Missing", at: directory.appendingPathComponent("1.mp3"))
    let new = PodcastEpisode.sample("New", at: directory.appendingPathComponent("2.mp3"))
    let existing = PodcastEpisode.sample("Existing", at: directory.appendingPathComponent("3.mp3"))
    try writeTempFile(at: new.fileURL)
    try writeTempFile(at: existing.fileURL)
    try writeTempFile(at: existing.transferredFileURL(in: destination))

    let episodes = [missing, new, existing]
    var started: [PodcastEpisode.ID] = []
    var progress = TransferProgress(episodes: episodes)
    for try await event in TransferClient.live().transfer(episodes, destination) {
      if case .started(let id) = event { started.append(id) }
      progress.apply(event)
    }

    #expect(started == episodes.map(\.id))
    #expect(progress.results[new.id] == .copied)
    #expect(progress.results[existing.id] == .skipped)
    #expect(
      progress.outcome(destination: destination).failed
        == [
          TransferFailure(source: missing.fileURL, reason: "The download is no longer on this Mac.")
        ]
    )
    #expect(FileManager.default.fileExists(atPath: new.transferredFileURL(in: destination).path))
  }

  @Test
  func aCopyThatIsCutOffIsNotTakenForTheEpisode() async throws {
    let directory = try makeTempDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let destination = directory.appendingPathComponent("destination")
    let episode = PodcastEpisode.sample("Episode", at: directory.appendingPathComponent("1.mp3"))
    try writeTempFile(at: episode.fileURL)

    let cutOff = try await TransferClient.live(fileManager: InterruptedFileManager())
      .outcome(of: [episode], at: destination)
    #expect(cutOff.failed.count == 1)
    #expect(await DestinationClient.live().transferredFiles([episode], destination).isEmpty)

    // What’s left when there was no chance to clean up, such as after a crash.
    try writeTempFile(at: destination.appendingPathComponent(".podcast-transfer/Other.mp3"))
    let retried = try await TransferClient.live().outcome(of: [episode], at: destination)
    #expect(retried.copied == 1)
    #expect(
      try FileManager.default.contentsOfDirectory(atPath: destination.path) == ["Sample Show"]
    )
  }

  @Test
  func aFailedCopyIsNotInTheWayOfAnotherEpisodeWithItsName() async throws {
    let directory = try makeTempDirectory()
    let destination = directory.appendingPathComponent("destination")
    let locked = destination.appendingPathComponent("Locked")
    let files = FileManager.default
    try files.createDirectory(at: locked, withIntermediateDirectories: true)
    try files.setAttributes([.posixPermissions: 0o500], ofItemAtPath: locked.path)
    defer {
      try? files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: locked.path)
      try? files.removeItem(at: directory)
    }
    let trailers = ["Locked", "Open"].map { show in
      PodcastEpisode.sample(
        "Trailer",
        from: show,
        at: directory.appendingPathComponent("\(show).mp3")
      )
    }
    for trailer in trailers { try writeTempFile(at: trailer.fileURL) }

    let outcome = try await TransferClient.live().outcome(of: trailers, at: destination)

    #expect(outcome.failed.count == 1)
    #expect(outcome.copied == 1)
    #expect(files.fileExists(atPath: destination.appendingPathComponent("Open/Trailer.mp3").path))
  }

  @Test
  func transferSaysWhetherTheDownloadOrTheDestinationCannotBeUsed() async throws {
    let directory = try makeTempDirectory()
    let destination = directory.appendingPathComponent("destination")
    let unreadable = PodcastEpisode.sample(
      "A",
      from: "A",
      at: directory.appendingPathComponent("1.mp3")
    )
    let locked = PodcastEpisode.sample(
      "B",
      from: "B",
      at: directory.appendingPathComponent("2.mp3")
    )
    try writeTempFile(at: unreadable.fileURL)
    try writeTempFile(at: locked.fileURL)
    let files = FileManager.default
    let lockedFolder = destination.appendingPathComponent("B")
    try files.createDirectory(at: lockedFolder, withIntermediateDirectories: true)
    try files.setAttributes([.posixPermissions: 0], ofItemAtPath: unreadable.fileURL.path)
    try files.setAttributes([.posixPermissions: 0o500], ofItemAtPath: lockedFolder.path)
    defer {
      try? files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: lockedFolder.path)
      try? files.removeItem(at: directory)
    }

    let outcome = try await TransferClient.live().outcome(
      of: [unreadable, locked],
      at: destination
    )

    #expect(
      outcome.failed.map(\.reason) == [
        "You don’t have permission to read the download.",
        "You don’t have permission to add files to “destination”.",
      ]
    )
  }

  @Test
  func transferStopsWhenTheDiskIsDisconnected() async {
    let destination = URL(fileURLWithPath: "/Volumes/\(UUID().uuidString)/podcasts")
    await #expect(throws: DestinationDisconnected(destination: Destination(destination))) {
      try await TransferClient.live().outcome(of: [.sample("Episode")], at: destination)
    }
  }
}

/// Writes part of a file and stops, like a disk that’s unplugged.
private final class InterruptedFileManager: FileManager, @unchecked Sendable {
  override func copyItem(at source: URL, to copy: URL) throws {
    try Data("de".utf8).write(to: copy)
    throw CocoaError(.fileWriteUnknown)
  }
}
