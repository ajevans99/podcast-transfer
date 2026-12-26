import Foundation

extension PodcastEpisode {
  /// Whether the download is a package of video and audio, which a transfer extracts audio from.
  public var isPackage: Bool { fileURL.pathExtension.lowercased() == "movpkg" }

  /// The file a transfer makes for this episode: named for the episode, in a folder for its show.
  public func transferredFileURL(in destination: URL) -> URL {
    destination.appendingPathComponent(podcastTitle).appendingPathComponent(transferredFileName)
  }

  private var transferredFileName: String {
    let title = Self.sanitized(title)
    let name =
      title.isEmpty
      ? Self.sanitized(fileURL.deletingPathExtension().lastPathComponent) : title
    let fileExtension = isPackage ? "m4a" : fileURL.pathExtension
    return fileExtension.isEmpty ? name : "\(name).\(fileExtension)"
  }

  /// Replaces characters that some file systems don’t allow.
  private static func sanitized(_ name: String) -> String {
    name.trimmingCharacters(in: .whitespacesAndNewlines)
      .components(separatedBy: CharacterSet(charactersIn: "/\\:?*\"<>|"))
      .joined(separator: "-")
      .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
      .trimmingCharacters(in: .whitespacesAndNewlines)
  }
}
