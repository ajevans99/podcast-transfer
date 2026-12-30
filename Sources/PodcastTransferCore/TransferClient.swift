import Dependencies
import Foundation

/// Copies episodes to a destination.
public struct TransferClient: Sendable {
  /// Copies episodes one at a time, reporting each as it starts, as it’s written and when it ends.
  /// One that can’t be copied is reported and the rest go on. The stream throws when none can be
  /// copied, such as when the destination’s disk is disconnected.
  public var transfer:
    @Sendable (_ episodes: [PodcastEpisode], _ destination: URL)
      -> AsyncThrowingStream<TransferEvent, any Error>

  public init(
    transfer:
      @escaping @Sendable (_ episodes: [PodcastEpisode], _ destination: URL)
      -> AsyncThrowingStream<TransferEvent, any Error>
  ) {
    self.transfer = transfer
  }
}

/// Something that happened to one episode during a transfer.
public enum TransferEvent: Equatable, Sendable {
  case started(PodcastEpisode.ID)
  /// How many bytes of the episode are at the destination so far.
  case wrote(PodcastEpisode.ID, bytes: Int64)
  case finished(PodcastEpisode.ID, TransferResult)
}

/// How a transfer ended for one episode.
public enum TransferResult: Equatable, Sendable {
  case copied
  /// The episode was already at the destination.
  case skipped
  case failed(String)
}

extension TransferClient {
  public static func live(fileManager: FileManager = .default) -> Self {
    let fileManager = UncheckedSendable(fileManager)

    return Self { episodes, destination in
      AsyncThrowingStream { continuation in
        let task = Task {
          do {
            try await transfer(episodes, to: destination, with: fileManager) {
              continuation.yield($0)
            }
            continuation.finish()
          } catch {
            continuation.finish(throwing: error)
          }
        }
        continuation.onTermination = { _ in task.cancel() }
      }
    }
  }

  private static func transfer(
    _ episodes: [PodcastEpisode],
    to destination: URL,
    with fileManager: UncheckedSendable<FileManager>,
    report: @escaping @Sendable (TransferEvent) -> Void
  ) async throws {
    try requireConnected(destination)
    let unfinished = destination.appendingPathComponent(".podcast-transfer")
    // What a transfer that was cut off left behind, such as by a disk that was unplugged.
    try? fileManager.wrappedValue.removeItem(at: unfinished)
    defer { try? fileManager.wrappedValue.removeItem(at: unfinished) }

    for episode in episodes {
      try Task.checkCancellation()
      report(.started(episode.id))
      do {
        let isCopied = try await copy(
          episode,
          to: destination,
          by: unfinished,
          with: fileManager
        ) { report(.wrote(episode.id, bytes: $0)) }
        report(.finished(episode.id, isCopied ? .copied : .skipped))
      } catch {
        // Without the disk, the rest would fail too, each for a less helpful reason.
        try requireConnected(destination)
        try Task.checkCancellation()
        let reason = reason(for: error, copying: episode, to: destination, with: fileManager)
        report(.finished(episode.id, .failed(reason)))
      }
    }
  }

  private static func requireConnected(_ url: URL) throws {
    let destination = Destination(url)
    guard destination.isConnected else {
      throw DestinationDisconnected(destination: destination)
    }
  }

  /// Why an episode wasn’t copied. The system’s messages name the download’s file, which has a number
  /// for a name, and don’t say whether it’s the download or the destination that can’t be used.
  private static func reason(
    for error: any Error,
    copying episode: PodcastEpisode,
    to destination: URL,
    with fileManager: UncheckedSendable<FileManager>
  ) -> String {
    let destination = Destination(destination)
    switch (error as? CocoaError)?.code {
    case .fileNoSuchFile, .fileReadNoSuchFile:
      return String(localized: "The download is no longer on this Mac.")
    case .fileReadNoPermission, .fileWriteNoPermission:
      let canReadDownload = PodcastLibraryAccess.withAccess {
        fileManager.wrappedValue.isReadableFile(atPath: episode.fileURL.path)
      }
      return canReadDownload
        ? String(localized: "You don’t have permission to add files to “\(destination.name)”.")
        : String(localized: "You don’t have permission to read the download.")
    case .fileWriteOutOfSpace:
      return String(localized: "“\(destination.deviceName)” doesn’t have enough space.")
    case .fileWriteVolumeReadOnly:
      return String(localized: "“\(destination.deviceName)” is read-only.")
    default:
      return error.localizedDescription
    }
  }

  /// Copies an episode to a hidden folder, then moves it into place, so a copy that’s cut off is never
  /// taken for the episode. The folder isn’t the show’s: many players play files in the order they
  /// were added to the disk, which renaming a file in its own folder can change on FAT32.
  ///
  /// Returns `false` when the episode is already at the destination.
  private static func copy(
    _ episode: PodcastEpisode,
    to destination: URL,
    by unfinished: URL,
    with fileManager: UncheckedSendable<FileManager>,
    wrote: @escaping @Sendable (Int64) -> Void
  ) async throws -> Bool {
    let target = episode.transferredFileURL(in: destination)
    guard !fileManager.wrappedValue.fileExists(atPath: target.path) else { return false }
    for folder in [unfinished, target.deletingLastPathComponent()] {
      try fileManager.wrappedValue.createDirectory(at: folder, withIntermediateDirectories: true)
    }
    let copy = unfinished.appendingPathComponent(target.lastPathComponent)
    // What’s left of a failed copy takes up space, and is in the way of another show’s episode with
    // the same name.
    defer { try? fileManager.wrappedValue.removeItem(at: copy) }
    if episode.isPackage {
      try await MediaPackageAudio.export(from: episode.fileURL, to: copy)
    } else {
      try await copyFile(at: episode.fileURL, to: copy, with: fileManager, wrote: wrote)
    }
    try fileManager.wrappedValue.moveItem(at: copy, to: target)
    return true
  }

  private static func copyFile(
    at source: URL,
    to copy: URL,
    with fileManager: UncheckedSendable<FileManager>,
    wrote: @escaping @Sendable (Int64) -> Void
  ) async throws {
    try await withThrowingTaskGroup(of: Void.self) { group in
      group.addTask {
        try PodcastLibraryAccess.withAccess {
          try fileManager.wrappedValue.copyItem(at: source, to: copy)
        }
      }
      group.addTask {
        // `copyItem` doesn’t report progress, but the file it writes grows.
        while !Task.isCancelled {
          let attributes = try? fileManager.wrappedValue.attributesOfItem(atPath: copy.path)
          if let bytes = attributes?[.size] as? Int64 { wrote(bytes) }
          try? await Task.sleep(for: .milliseconds(100))
        }
      }
      defer { group.cancelAll() }
      try await group.next()
    }
  }

  /// Copies nothing, and says that it copied everything.
  public static let preview: Self = .init { episodes, _ in
    AsyncThrowingStream { continuation in
      for episode in episodes {
        continuation.yield(.started(episode.id))
        continuation.yield(.finished(episode.id, .copied))
      }
      continuation.finish()
    }
  }
}

extension TransferClient: DependencyKey {
  public static let liveValue: Self = .live()
  public static let previewValue: Self = .preview
  public static let testValue: Self = .init { _, _ in
    unimplemented("TransferClient.transfer", placeholder: .finished(throwing: nil))
  }
}

extension DependencyValues {
  public var transferClient: TransferClient {
    get { self[TransferClient.self] }
    set { self[TransferClient.self] = newValue }
  }
}
