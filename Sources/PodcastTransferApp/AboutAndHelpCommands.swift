import Dependencies
import PodcastTransferCore
import PodcastTransferTelemetry
import SwiftUI

/// Podcast Transfer > About Podcast Transfer, and the Help menu.
struct AboutAndHelpCommands: Commands {
  @Dependency(\.aboutInfoClient) private var aboutInfoClient
  @Dependency(\.telemetryClient) private var telemetryClient

  private static let repository = "https://github.com/ajevans99/podcast-transfer"

  var body: some Commands {
    CommandGroup(replacing: .appInfo) {
      Button("About Podcast Transfer") {
        telemetryClient.track(.toolbarAction(.appInfo))
        AboutPanel.show(aboutInfoClient.load())
      }
    }
    CommandGroup(replacing: .help) {
      let info = aboutInfoClient.load()
      HelpLink(String(localized: "Podcast Transfer Help"), Self.repository + "#readme")
        .keyboardShortcut("?")
      HelpLink(String(localized: "Keyboard Shortcuts"), Self.repository + "#keyboard-shortcuts")
      Divider()
      HelpLink(String(localized: "Release Notes"), Self.repository + "/releases")
      HelpLink(String(localized: "Report an Issue…"), Self.repository + "/issues/new")
      HelpLink(String(localized: "Privacy"), Self.repository + "#privacy")
      Divider()
      if let homepage = info.homepageURL { Link("Podcast Transfer Website", destination: homepage) }
      ForEach(info.supportLinks) { Link($0.title, destination: $0.url) }
    }
  }
}

private struct HelpLink: View {
  var title: String
  var address: String

  init(_ title: String, _ address: String) {
    self.title = title
    self.address = address
  }

  var body: some View {
    if let url = URL(string: address) { Link(title, destination: url) }
  }
}
