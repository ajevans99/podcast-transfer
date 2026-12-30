import Foundation
import PodcastTransferCore

/// Something to jump to: a place in the sidebar or an episode.
public struct PaletteItem: Identifiable, Equatable, Sendable {
  public enum Target: Equatable, Sendable {
    case sidebar(WindowModel.SidebarItem)
    case episode(PodcastEpisode)
  }

  public var target: Target
  public var name: String
  /// What it’s in, such as an episode’s show.
  public var context: String?
  /// What it is.
  public var kind: String

  public var id: String {
    switch target {
    case .sidebar(.allEpisodes): "all"
    case .sidebar(.destination): "destination"
    case .sidebar(.show(let id)): "show \(id)"
    case .episode(let episode): "episode \(episode.id)"
    }
  }
}

/// An item that matches what was typed, and which characters of its name do.
public struct PaletteResult: Identifiable, Equatable, Sendable {
  public var item: PaletteItem
  public var offsets: [Int]
  var score: Int

  public var id: String { item.id }
}

extension WindowModel {
  private static let resultLimit = 60

  /// The items that match `query`, best first. Without a query, everything in the sidebar.
  public func paletteResults(for query: String) -> [PaletteResult] {
    let query = query.trimmingCharacters(in: .whitespaces)
    var items = [
      PaletteItem(
        target: .sidebar(.allEpisodes),
        name: String(localized: "All Episodes"),
        kind: String(localized: "Library")
      )
    ]
    if let destination = library.destination {
      items.append(
        PaletteItem(
          target: .sidebar(.destination),
          name: destination.name,
          context: destination.volumeName == destination.name ? nil : destination.volumeName,
          kind: String(localized: "Destination")
        )
      )
    }
    items += library.shows.map {
      PaletteItem(target: .sidebar(.show($0.id)), name: $0.title, kind: String(localized: "Show"))
    }
    guard !query.isEmpty else {
      return items.map { PaletteResult(item: $0, offsets: [], score: 0) }
    }

    items += library.episodes.map {
      PaletteItem(
        target: .episode($0),
        name: $0.title,
        context: $0.podcastTitle,
        kind: String(localized: "Episode")
      )
    }
    let results = items.compactMap { item -> PaletteResult? in
      guard let match = FuzzyMatch(query, in: item.name) else { return nil }
      // A place comes before an episode with a name that matches as well.
      let bias = if case .episode = item.target { 0 } else { 50 }
      return PaletteResult(item: item, offsets: match.offsets, score: match.score + bias)
    }
    return Array(results.sorted { $0.score > $1.score }.prefix(Self.resultLimit))
  }
}

/// How well what was typed matches a name. A run of characters beats scattered ones, which have to
/// begin at the start of a word. The start of the name or of a word beats the middle, and a short
/// name beats a long one. Case and accents don’t matter.
struct FuzzyMatch: Equatable {
  var score: Int
  /// The matching characters’ places in the name, to highlight.
  var offsets: [Int]

  init?(_ query: String, in name: String) {
    let needle = Self.folded(query)
    let characters = Array(name)
    let haystack = Self.folded(name)
    guard !needle.isEmpty, needle.count <= haystack.count else { return nil }
    let lengthPenalty = haystack.count - needle.count

    let start = (0...lengthPenalty).first {
      haystack[$0..<$0 + needle.count].elementsEqual(needle)
    }
    if let start {
      score = 1_000 - start * 4 - lengthPenalty
      if start == 0 { score += 500 }
      if Self.isWordStart(start, in: characters) { score += 200 }
      if lengthPenalty == 0 { score += 1_000 }
      offsets = Array(start..<start + needle.count)
      return
    }

    let first = haystack.indices.first {
      haystack[$0] == needle[0] && Self.isWordStart($0, in: characters)
    }
    guard let first else { return nil }
    score = -lengthPenalty
    offsets = []
    for offset in first..<haystack.count
    where offsets.count < needle.count && haystack[offset] == needle[offsets.count] {
      score += 10
      if offsets.last == offset - 1 { score += 15 }
      if Self.isWordStart(offset, in: characters) { score += 25 }
      offsets.append(offset)
    }
    guard offsets.count == needle.count else { return nil }
    score -= first * 2
  }

  /// Lowercase and without accents. The result always has as many characters as the text, so places
  /// in one are places in the other.
  private static func folded(_ text: String) -> [Character] {
    let folded = Array(
      text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    )
    return folded.count == text.count ? folded : text.map { $0.lowercased().first ?? $0 }
  }

  private static func isWordStart(_ offset: Int, in characters: [Character]) -> Bool {
    offset == 0 || !(characters[offset - 1].isLetter || characters[offset - 1].isNumber)
  }
}
