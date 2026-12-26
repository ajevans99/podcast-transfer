import Foundation

extension UserDefaults {
  /// Opens a window where version 1 left its own, unless the window already has a place.
  ///
  /// SwiftUI saves a window’s frame under the window’s name. Version 1 didn’t name its window, so
  /// SwiftUI named it after the type of what was in it, which macOS versions spell differently.
  public func keepWindowFrame(for windowID: String) {
    let key = "NSWindow Frame \(windowID)-AppWindow-1"
    guard object(forKey: key) == nil else { return }
    let old = dictionaryRepresentation().filter { name, _ in
      name.hasPrefix("NSWindow Frame SwiftUI.") && name.contains("PodcastTransferView")
        && name.hasSuffix("-AppWindow-1")
    }
    // Someone who updated macOS can have two. The newest spelling is last.
    if let frame = old.max(by: { $0.key < $1.key })?.value { set(frame, forKey: key) }
  }
}
