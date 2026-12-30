import Foundation
import PodcastTransferCore
import UniformTypeIdentifiers

extension PodcastEpisode {
  var dateText: String? { createdAt?.formatted(date: .abbreviated, time: .omitted) }

  /// Such as “38 min” or “1 hr, 15 min”.
  var durationText: String? {
    guard let duration, duration > 0 else { return nil }
    let length = Duration.seconds(duration)
    return duration < 60
      ? length.formatted(.units(allowed: [.seconds], width: .abbreviated))
      : length.formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
  }

  var sizeText: String { fileSize.formatted(.byteCount(style: .file)) }

  /// The exact length, such as “38:06” or “1:15:21”.
  var lengthText: String? { Self.lengthText(of: [self]) }

  /// The length of several episodes together, leaving out any whose length isn’t known.
  static func lengthText(of episodes: [PodcastEpisode]) -> String? {
    let seconds = episodes.reduce(0) { $0 + ($1.duration ?? 0) }
    guard seconds > 0 else { return nil }
    return Duration.seconds(seconds)
      .formatted(.time(pattern: seconds < 3_600 ? .minuteSecond : .hourMinuteSecond))
  }

  /// What kind of file it is, such as “MP3 audio”.
  var kindText: String {
    if isPackage { return String(localized: "Downloaded stream") }
    return UTType(filenameExtension: fileURL.pathExtension)?.localizedDescription
      ?? fileURL.pathExtension.uppercased()
  }
}
