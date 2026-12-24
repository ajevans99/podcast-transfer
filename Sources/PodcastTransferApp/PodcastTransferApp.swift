import Dependencies
import OSLog
import PodcastTransferFeature
import PodcastTransferTelemetry
import PodcastTransferUI
import SwiftUI

@main
struct PodcastTransferApp: App {
  @State private var library: PodcastTransferViewModel

  private static let logger = Logger(subsystem: "PodcastTransfer", category: "Telemetry")

  /// The name that SwiftUI made for earlier versions’ windows from the type of what was in them. With
  /// it, windows stay where people put them when they update.
  private static let windowID =
    "SwiftUI.WindowGroup<SwiftUI.ModifiedContent<PodcastTransferUI.PodcastTransferView, "
    + "SwiftUI._EnvironmentKeyWritingModifier<Swift.Optional<"
    + "PodcastTransferUI.PodcastTransferSceneModel>>>>-1"

  init() {
    prepareDependencies {
      $0.podcastLibrary = .live()
      $0.transferClient = .live()
      $0.telemetryClient = .live()
    }
    _library = State(initialValue: PodcastTransferViewModel())

    let rawAppID =
      (Bundle.main.object(forInfoDictionaryKey: "PodcastTransferTelemetryAppID") as? String) ?? ""
    let appID = rawAppID.trimmingCharacters(in: .whitespacesAndNewlines)

    guard !appID.isEmpty else {
      Self.logger.warning(
        "Telemetry not configured: PodcastTransferTelemetryAppID is missing/empty"
      )
      return
    }

    guard UUID(uuidString: appID) != nil else {
      Self.logger.error(
        "Telemetry not configured: PodcastTransferTelemetryAppID is not a valid UUID"
      )
      return
    }

    TelemetryClient.liveValue.configure(.init(appID: appID))
    Self.logger.info("Telemetry configured")
  }

  var body: some Scene {
    WindowGroup(id: Self.windowID) {
      PodcastTransferView(library: library)
    }
    .defaultSize(width: 1160, height: 760)
    .commands {
      PodcastTransferCommands()
      AboutAndHelpCommands()
    }
  }
}
