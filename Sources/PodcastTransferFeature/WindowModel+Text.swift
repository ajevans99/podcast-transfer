import Foundation
import PodcastTransferCore

extension WindowModel {
  public var title: String {
    switch item {
    case .allEpisodes: String(localized: "All Episodes")
    case .destination: library.destination?.name ?? ""
    case .show(let id): id
    }
  }

  public var subtitle: String {
    switch item {
    case .allEpisodes:
      library.shows.isEmpty ? "" : Self.count(library.shows.count, "show")
    case .destination: library.destination?.displayPath ?? ""
    case .show(let id): show?.author.flatMap { $0 == id ? nil : $0 } ?? ""
    }
  }

  /// How many episodes there are, or how many of them are selected or match the search. It’s `nil`
  /// when that isn’t known, such as for a disk that isn’t connected.
  public var countText: String? {
    let isKnown =
      item == .destination
      ? library.destinationStatus == .ready
      : library.libraryStatus == .loaded || library.libraryStatus == .empty
    guard isKnown else { return nil }
    let total = allEpisodes.count
    let selected = selectedEpisodes.count
    if selected > 0 {
      return total == 1
        ? String(localized: "\(selected.formatted()) of \(total.formatted()) episode selected")
        : String(localized: "\(selected.formatted()) of \(total.formatted()) episodes selected")
    }
    let visible = visibleEpisodes.count
    if visible < total {
      return total == 1
        ? String(localized: "\(visible.formatted()) of \(total.formatted()) episode")
        : String(localized: "\(visible.formatted()) of \(total.formatted()) episodes")
    }
    return Self.count(total, "episode")
  }

  /// The size of what ``countText`` counts, or `nil` if that’s nothing.
  public var sizeText: String? {
    let episodes = selectedEpisodes.isEmpty ? visibleEpisodes : selectedEpisodes
    guard !episodes.isEmpty else { return nil }
    return episodes.reduce(0) { $0 + $1.fileSize }.formatted(.byteCount(style: .file))
  }

  public var transferHelp: String {
    guard let destination = library.destination else {
      return String(localized: "Choose where to copy episodes")
    }
    if library.isTransferring { return String(localized: "Copying to “\(destination.name)”") }
    if library.destinationStatus == .disconnected {
      return String(localized: "Connect “\(destination.deviceName)” to transfer episodes to it")
    }
    let count = item == .destination ? 0 : selectedEpisodes.count
    return count == 0
      ? String(localized: "Select episodes to copy to “\(destination.name)”")
      : String(localized: "Copy \(Self.count(count, "episode")) to “\(destination.name)” (⌘↩)")
  }

  public var deletionTitle: String {
    guard let deletion else { return "" }
    return deletion.count == 1
      ? String(localized: "Delete “\(deletion[0].title)”?")
      : String(localized: "Delete \(Self.count(deletion.count, "episode"))?")
  }

  public var deletionMessage: String {
    let destination = library.destination?.name ?? ""
    return deletion?.count == 1
      ? String(
        localized:
          "This permanently deletes the file from “\(destination)”. Your Podcasts library doesn’t change."
      )
      : String(
        localized:
          "This permanently deletes the files from “\(destination)”. Your Podcasts library doesn’t change."
      )
  }

  public nonisolated static func count(_ count: Int, _ noun: String) -> String {
    // Keep this public helper source-compatible; every app caller uses one of these nouns.
    switch noun {
    case "episode":
      count == 1
        ? String(localized: "\(count.formatted()) episode")
        : String(localized: "\(count.formatted()) episodes")
    case "Episode":
      count == 1
        ? String(localized: "\(count.formatted()) Episode")
        : String(localized: "\(count.formatted()) Episodes")
    case "show":
      count == 1
        ? String(localized: "\(count.formatted()) show")
        : String(localized: "\(count.formatted()) shows")
    default:
      "\(count.formatted()) \(noun)\(count == 1 ? "" : "s")"
    }
  }
}

extension TransferOutcome {
  /// Such as “Copied 3 episodes, 2 already there, 1 couldn’t be copied”.
  public var text: String {
    [transferredText, failedText].compactMap { $0 }.joined(separator: ", ")
  }

  /// What’s at the destination now, such as “Copied 3 episodes, 2 already there”.
  public var transferredText: String? {
    switch (copied, skipped) {
    case (0, 0): nil
    case (0, _):
      skipped == 1
        ? String(localized: "\(skipped.formatted()) episode already there")
        : String(localized: "\(skipped.formatted()) episodes already there")
    case (_, 0):
      copied == 1
        ? String(localized: "Copied \(copied.formatted()) episode")
        : String(localized: "Copied \(copied.formatted()) episodes")
    default:
      copied == 1
        ? String(
          localized: "Copied \(copied.formatted()) episode, \(skipped.formatted()) already there"
        )
        : String(
          localized: "Copied \(copied.formatted()) episodes, \(skipped.formatted()) already there"
        )
    }
  }

  /// What isn’t, such as “2 couldn’t be copied”.
  public var failedText: String? {
    guard !failed.isEmpty else { return nil }
    let count = failed.count
    if transferredText == nil {
      return count == 1
        ? String(localized: "\(count.formatted()) episode couldn’t be copied")
        : String(localized: "\(count.formatted()) episodes couldn’t be copied")
    }
    return String(localized: "\(count.formatted()) couldn’t be copied")
  }
}
