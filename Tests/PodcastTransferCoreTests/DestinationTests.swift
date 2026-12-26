import Foundation
import PodcastTransferCore
import Testing

@Suite
struct DestinationTests {
  @Test
  func aFolderOnAnExternalDiskKnowsItsDisk() {
    let folder = Destination(URL(fileURLWithPath: "/Volumes/MP3 Player/Audio/podcasts"))
    #expect(folder.name == "podcasts")
    #expect(folder.volumeName == "MP3 Player")
    #expect(folder.deviceName == "MP3 Player")

    let disk = Destination(URL(fileURLWithPath: "/Volumes/MP3 Player"))
    #expect(disk.name == "MP3 Player")
    #expect(disk.volumeName == "MP3 Player")
  }

  @Test
  func aFolderInTheHomeFolderHasNoDiskAndAShortPath() {
    let home = FileManager.default.homeDirectoryForCurrentUser
    let folder = Destination(home.appendingPathComponent("Music/podcasts"))
    #expect(folder.volumeName == nil)
    #expect(folder.deviceName == "podcasts")
    #expect(folder.displayPath == "~/Music/podcasts")
    #expect(Destination(URL(fileURLWithPath: home.path + "-2")).displayPath == home.path + "-2")
  }

  @Test
  func onlyAFolderOnAMissingDiskIsDisconnected() async {
    let volumes = VolumeClient.live()
    let missing = URL(fileURLWithPath: "/Volumes/\(UUID().uuidString)/podcasts")
    #expect(await !volumes.isConnected(missing))
    #expect(await volumes.isConnected(FileManager.default.temporaryDirectory))
  }
}
