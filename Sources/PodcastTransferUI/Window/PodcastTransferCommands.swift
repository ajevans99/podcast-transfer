import PodcastTransferCore
import PodcastTransferFeature
import SwiftUI

extension FocusedValues {
  /// The key window’s model.
  @Entry var window: WindowModel?
}

/// The app’s menus, apart from About and Help.
public struct PodcastTransferCommands: Commands {
  @FocusedValue(\.window) private var window

  public init() {}

  public var body: some Commands {
    SidebarCommands()
    CommandGroup(after: .newItem) { FileItems(window: window) }
    CommandGroup(after: .pasteboard) {
      Button("Deselect All") { window?.deselectAllButtonTapped() }
        .keyboardShortcut("a", modifiers: [.command, .shift])
        .disabled(window?.selection.isEmpty ?? true)
    }
    CommandGroup(after: .textEditing) {
      Button("Search Episodes") { searchCommandChosen() }
        .keyboardShortcut("f")
        .disabled(window?.isBrowsing != true)
    }
    CommandGroup(before: .sidebar) { PresentationItems(window: window) }
    CommandGroup(after: .sidebar) { ViewItems(window: window) }
    CommandMenu("Go") { GoItems(window: window) }
    CommandMenu("Episode") { EpisodeItems(window: window) }
  }

  private func searchCommandChosen() {
    window?.isSearching = true
    // Someone who clicked an episode during a search is still searching, so that changes nothing.
    // This gives the keyboard back to the field.
    let items = NSApp.keyWindow?.toolbar?.items ?? []
    items.lazy.compactMap { $0 as? NSSearchToolbarItem }.first?.beginSearchInteraction()
  }
}

// Each group is a view, which keeps its titles and what’s dimmed up to date with the window.

private struct FileItems: View {
  var window: WindowModel?

  var body: some View {
    let volume = window?.library.destination?.deviceName
    Section {
      Button("Choose Destination…") { window?.chooseDestinationButtonTapped() }
        .keyboardShortcut("d", modifiers: [.command, .shift])
        .disabled(window?.canChooseDestination != true)
      Button(volume.map { String(localized: "Eject “\($0)”") } ?? String(localized: "Eject")) {
        Task { await window?.ejectButtonTapped() }
      }
      .keyboardShortcut("e")
      .disabled(window?.canEject != true)
    }
    Section {
      Button("Open Podcasts") {
        window?.openPodcastsButtonTapped()
        PodcastsApp.open()
      }
    }
  }
}

private struct PresentationItems: View {
  var window: WindowModel?

  var body: some View {
    Section {
      if let window, window.isBrowsing {
        PresentationToggles(window: window)
      } else {
        PresentationToggles(window: nil)
          .disabled(true)
      }
    }
  }
}

private struct PresentationToggles: View {
  var window: WindowModel?
  @State private var none = WindowModel.Presentation.grouped

  var body: some View {
    let presentation = window.map { Bindable($0).presentation } ?? $none
    Toggle("as List", isOn: presentation[is: .grouped])
      .keyboardShortcut("1")
    Toggle("as Table", isOn: presentation[is: .table])
      .keyboardShortcut("2")
  }
}

private struct ViewItems: View {
  var window: WindowModel?

  var body: some View {
    Button(
      window?.isInspectorPresented == true
        ? String(localized: "Hide Inspector") : String(localized: "Show Inspector")
    ) {
      window?.isInspectorPresented.toggle()
    }
    .keyboardShortcut("i", modifiers: [.command, .control])
    .disabled(window?.isBrowsing != true)
    Section {
      Button("Refresh") { Task { await window?.refreshButtonTapped() } }
        .keyboardShortcut("r")
        .disabled(window?.library.isLoading != false)
    }
  }
}

private struct GoItems: View {
  var window: WindowModel?

  var body: some View {
    Button("Jump To…") { window?.isPalettePresented = true }
      .keyboardShortcut("k")
      .disabled(window?.isBrowsing != true)
    Divider()
    Button("All Episodes") { window?.sidebarSelection = .allEpisodes }
      .disabled(window == nil)
    Button("Destination") { window?.sidebarSelection = .destination }
      .disabled(window?.library.destination == nil)
  }
}

private struct EpisodeItems: View {
  var window: WindowModel?

  var body: some View {
    let count = window?.selectedEpisodes.count ?? 0
    Button(
      count > 1 && window?.item != .destination
        ? String(localized: "Transfer \(count) Episodes") : String(localized: "Transfer")
    ) {
      Task { await window?.transferButtonTapped() }
    }
    .keyboardShortcut(.return)
    .disabled(window?.canTransfer != true)
    Divider()
    Button("Show Details") { window?.isInspectorPresented = true }
      .disabled(count == 0)
    Button("Show in Finder") {
      guard let window else { return }
      NSWorkspace.shared.activateFileViewerSelecting(window.selectedEpisodes.map(\.fileURL))
    }
    .keyboardShortcut("r", modifiers: [.command, .shift])
    .disabled(count == 0)
    Divider()
    Button("Delete from Destination…") { deleteCommandChosen() }
      .keyboardShortcut(.delete)
      .disabled(window?.canDelete != true)
  }

  private func deleteCommandChosen() {
    // While someone is typing, ⌘⌫ deletes text, but a menu’s shortcut comes before a field’s.
    if NSApp.currentEvent?.type == .keyDown,
      let text = NSApp.keyWindow?.firstResponder as? NSTextView
    {
      text.doCommand(by: #selector(NSResponder.deleteToBeginningOfLine))
    } else {
      window?.deleteButtonTapped()
    }
  }
}
