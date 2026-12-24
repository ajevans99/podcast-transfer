import Foundation

extension PodcastEpisode {
  /// The date to sort by. Episodes without one come last when the newest is first.
  public var createdAtSortable: Date { createdAt ?? .distantPast }

  /// The length to sort by.
  public var durationSortable: TimeInterval { duration ?? 0 }
}

extension Sequence<PodcastEpisode> {
  /// The newest first. Episodes from the same moment, such as one in parts, are in order of title.
  public func newestFirst() -> [PodcastEpisode] {
    sorted {
      $0.createdAtSortable == $1.createdAtSortable
        ? $0.title.localizedStandardCompare($1.title) == .orderedAscending
        : $0.createdAtSortable > $1.createdAtSortable
    }
  }
}
