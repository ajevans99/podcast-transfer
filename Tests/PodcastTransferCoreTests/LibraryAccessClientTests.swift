import Foundation
import PodcastTransferCore
import Testing

@Suite
struct LibraryAccessClientTests {
  /// Only folders that are refused, because granting access replaces what the app has saved.
  @Test(arguments: ["Music", "Containers/podcasts-old", "Containers/podcasts/Documents"])
  func refusesAFolderWithoutTheWholeLibrary(path: String) throws {
    let directory = try makeTempDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let client = LibraryAccessClient.live(
      library: directory.appendingPathComponent("Containers/podcasts")
    )

    let folder = directory.appendingPathComponent(path)
    #expect(throws: NotPodcastsLibrary.self) { try client.grant(folder) }
  }
}
