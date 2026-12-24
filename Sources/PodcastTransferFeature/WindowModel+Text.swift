import Foundation
import PodcastTransferCore

extension WindowModel {
  public var title: String {
    switch item {
    case .allEpisodes: "All Episodes"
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
    if selected > 0 { return "\(selected.formatted()) of \(Self.count(total, "episode")) selected" }
    let visible = visibleEpisodes.count
    if visible < total { return "\(visible.formatted()) of \(Self.count(total, "episode"))" }
    return Self.count(total, "episode")
  }

  /// The size of what ``countText`` counts, or `nil` if that’s nothing.
  public var sizeText: String? {
    let episodes = selectedEpisodes.isEmpty ? visibleEpisodes : selectedEpisodes
    guard !episodes.isEmpty else { return nil }
    return episodes.reduce(0) { $0 + $1.fileSize }.formatted(.byteCount(style: .file))
  }

  public var transferHelp: String {
    guard let destination = library.destination else { return "Choose where to copy episodes" }
    if library.isTransferring { return "Copying to “\(destination.name)”" }
    if library.destinationStatus == .disconnected {
      return "Connect “\(destination.deviceName)” to transfer episodes to it"
    }
    let count = item == .destination ? 0 : selectedEpisodes.count
    return count == 0
      ? "Select episodes to copy to “\(destination.name)”"
      : "Copy \(Self.count(count, "episode")) to “\(destination.name)” (⌘↩)"
  }

  public var deletionTitle: String {
    guard let deletion else { return "" }
    return deletion.count == 1
      ? "Delete “\(deletion[0].title)”?" : "Delete \(Self.count(deletion.count, "episode"))?"
  }

  public var deletionMessage: String {
    let files = deletion?.count == 1 ? "the file" : "the files"
    return "This permanently deletes \(files) from “\(library.destination?.name ?? "")”. "
      + "Your Podcasts library doesn’t change."
  }

  public nonisolated static func count(_ count: Int, _ noun: String) -> String {
    "\(count.formatted()) \(noun)\(count == 1 ? "" : "s")"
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
    case (0, _): "\(WindowModel.count(skipped, "episode")) already there"
    case (_, 0): "Copied \(WindowModel.count(copied, "episode"))"
    default:
      "Copied \(WindowModel.count(copied, "episode")), \(skipped.formatted()) already there"
    }
  }

  /// What isn’t, such as “2 couldn’t be copied”.
  public var failedText: String? {
    guard !failed.isEmpty else { return nil }
    let count =
      transferredText == nil
      ? WindowModel.count(failed.count, "episode") : failed.count.formatted()
    return "\(count) couldn’t be copied"
  }
}
