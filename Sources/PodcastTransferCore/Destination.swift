import Foundation

/// A folder that episodes are copied to.
public struct Destination: Hashable, Sendable {
  public var url: URL

  public init(_ url: URL) {
    self.url = url
  }

  /// The folder’s name, which is the disk’s name when the destination is a whole disk.
  public var name: String { url.lastPathComponent }

  /// The external disk the folder is on. It comes from the path, so it’s known while the disk is
  /// disconnected too.
  public var volumeName: String? {
    let components = url.standardizedFileURL.pathComponents
    guard components.count > 2, components[1] == "Volumes" else { return nil }
    return components[2]
  }

  /// The disk’s name for a folder on an external disk, or else the folder’s.
  public var deviceName: String { volumeName ?? name }

  /// The folder’s path, with the home folder as `~`.
  public var displayPath: String {
    let path = url.standardizedFileURL.path
    let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
    guard path == home || path.hasPrefix(home + "/") else { return path }
    return "~" + path.dropFirst(home.count)
  }

  /// Whether the disk the folder is on is connected. A folder in `/Volumes` that isn’t a disk is
  /// left over from one, and copying there would fill the startup disk.
  var isConnected: Bool {
    guard let volumeName else { return true }
    let volume = URL(fileURLWithPath: "/Volumes").appendingPathComponent(volumeName)
    return (try? volume.resolvingSymlinksInPath().resourceValues(forKeys: [.isVolumeKey]))?
      .isVolume == true
  }
}

extension Destination {
  /// Whether the folder is part of the Podcasts library, whose files are Apple’s.
  public var isInPodcastsLibrary: Bool {
    PodcastLibraryPaths.applePodcastsGroupContainer().contains(url)
  }

  /// Checks that a file is a copy at the destination, not a download in the Podcasts library.
  public func checkDeletion(of file: URL) throws {
    guard !PodcastLibraryPaths.applePodcastsGroupContainer().contains(file) else {
      throw DeletionRefused.inPodcastsLibrary
    }
    guard url.contains(file) else { throw DeletionRefused.notAtDestination(self) }
  }
}

extension URL {
  /// Whether this folder is, or has in it, a file or folder.
  func contains(_ other: URL) -> Bool {
    let components = { (url: URL) in
      url.resolvingSymlinksInPath().standardizedFileURL.pathComponents
    }
    return components(other).starts(with: components(self))
  }
}

/// Reports that a file wasn’t deleted because it isn’t a copy at the destination.
public enum DeletionRefused: LocalizedError, Equatable {
  case inPodcastsLibrary
  case notAtDestination(Destination)

  public var errorDescription: String? {
    switch self {
    case .inPodcastsLibrary:
      String(
        localized: "This download is in your Podcasts library. To delete it, use Apple Podcasts."
      )
    case .notAtDestination(let destination):
      String(localized: "The file isn’t in “\(destination.name)”.")
    }
  }
}

/// Reports that a folder can’t be the destination because it’s in the Podcasts library.
public struct DestinationInPodcastsLibrary: LocalizedError, Equatable {
  public var destination: Destination

  public init(destination: Destination) {
    self.destination = destination
  }

  public var errorDescription: String? {
    String(
      localized:
        "“\(destination.name)” is in your Podcasts library. Choose a folder somewhere else."
    )
  }
}

/// Reports that a transfer can’t start, or can’t go on, because the destination’s disk is missing.
public struct DestinationDisconnected: LocalizedError, Equatable {
  public var destination: Destination

  public init(destination: Destination) {
    self.destination = destination
  }

  public var errorDescription: String? {
    String(localized: "“\(destination.deviceName)” isn’t connected.")
  }
}
