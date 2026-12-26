import Foundation
import Testing

@testable import PodcastTransferFeature

@Suite
struct SavedWindowFrameTests {
  /// The names that macOS 15 and macOS 27 gave version 1’s window.
  private static let sequoia =
    "NSWindow Frame SwiftUI.ModifiedContent<PodcastTransferUI.PodcastTransferView, "
    + "SwiftUI._EnvironmentKeyWritingModifier<Swift.Optional<"
    + "PodcastTransferUI.PodcastTransferSceneModel>>>-1-AppWindow-1"
  private static let macOS27 =
    "NSWindow Frame SwiftUI.WindowGroup<SwiftUI.ModifiedContent<"
    + "PodcastTransferUI.PodcastTransferView, SwiftUI._EnvironmentKeyWritingModifier<"
    + "Swift.Optional<PodcastTransferUI.PodcastTransferSceneModel>>>>-1-AppWindow-1"
  private static let current = "NSWindow Frame main-AppWindow-1"

  /// Settings with these saved windows, after the app has opened its own.
  private func settings(_ saved: [String: String]) throws -> [String: String] {
    let suite = "SavedWindowFrameTests-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    for (name, frame) in saved { defaults.set(frame, forKey: name) }
    defaults.keepWindowFrame(for: "main")
    return defaults.persistentDomain(forName: suite) as? [String: String] ?? [:]
  }

  @Test(arguments: [sequoia, macOS27])
  func windowOpensWhereVersion1LeftIt(name: String) throws {
    #expect(try settings([name: "410 240 1030 710"])[Self.current] == "410 240 1030 710")
  }

  @Test
  func windowPrefersItsOwnPlaceThenTheNewestOne() throws {
    let saved = [Self.sequoia: "older", Self.macOS27: "newer"]
    #expect(try settings(saved)[Self.current] == "newer")
    #expect(try settings(saved.merging([Self.current: "own"]) { $1 })[Self.current] == "own")
    #expect(try settings(["NSWindow Frame Settings": "other"])[Self.current] == nil)
  }
}
