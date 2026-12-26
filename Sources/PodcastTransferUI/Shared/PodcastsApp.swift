import AppKit

enum PodcastsApp {
  static func open() {
    let workspace = NSWorkspace.shared
    if let app = workspace.urlForApplication(withBundleIdentifier: "com.apple.podcasts") {
      workspace.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
    } else if let link = URL(string: "podcast://") {
      workspace.open(link)
    }
  }
}
