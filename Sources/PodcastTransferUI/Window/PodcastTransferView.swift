import PodcastTransferFeature
import SwiftUI

/// The app’s window. Windows share the library, the destination and the transfer, and each has its
/// own selection.
public struct PodcastTransferView: View {
  private let library: PodcastTransferViewModel
  @State private var window: WindowModel?
  @State private var artworkLoader = ArtworkLoader()

  public init(library: PodcastTransferViewModel) {
    self.library = library
  }

  public var body: some View {
    ZStack {
      if let window {
        WindowView(window: window)
      }
    }
    .frame(minWidth: 720, minHeight: 420)
    .environment(\.artworkLoader, artworkLoader)
    .onAppear {
      if window == nil { window = WindowModel(library: library) }
    }
    .task { await library.task() }
  }
}

struct WindowView: View {
  @Bindable var window: WindowModel

  // The names are from before the inspector showed episodes, so windows keep what they had.
  @SceneStorage("podcastTransfer.sourcePresentation")
  private var savedPresentation = WindowModel.Presentation.grouped
  @SceneStorage("podcastTransfer.isDestinationInspectorPresented")
  private var savedInspector = false

  private var library: PodcastTransferViewModel { window.library }

  var body: some View {
    ZStack {
      if window.isBrowsing {
        SplitView(window: window, grantAccess: grantAccess)
          .transition(.opacity)
      } else {
        WelcomeView(grantAccess: grantAccess)
          .transition(.opacity)
      }
    }
    .animation(.easeInOut(duration: 0.25), value: window.isBrowsing)
    .modifier(Dialogs(window: window))
    .focusedSceneValue(\.window, window)
    .onAppear {
      window.restore(presentation: savedPresentation, isInspectorPresented: savedInspector)
    }
    .onChange(of: window.presentation) { _, presentation in savedPresentation = presentation }
    .onChange(of: window.isInspectorPresented) { _, isPresented in savedInspector = isPresented }
  }

  private func grantAccess() {
    let panel = NSOpenPanel()
    panel.canChooseFiles = false
    panel.canChooseDirectories = true
    panel.allowsMultipleSelection = false
    panel.directoryURL = library.librarySuggestedFolder
    panel.message =
      String(
        localized:
          "This folder holds your Podcasts library. Click Grant Access to let Podcast Transfer read it."
      )
    panel.prompt = String(localized: "Grant Access")
    guard panel.runModal() == .OK, let folder = panel.url else { return }
    Task { await window.libraryFolderChosen(folder) }
  }
}

/// The sidebar, the episodes and the inspector.
private struct SplitView: View {
  @Bindable var window: WindowModel
  var grantAccess: () -> Void

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.colorSchemeContrast) private var contrast
  @FocusState private var isListFocused: Bool

  var body: some View {
    NavigationSplitView {
      SidebarView(window: window)
        .navigationSplitViewColumnWidth(min: 200, ideal: 240, max: 360)
    } detail: {
      EpisodesView(window: window, grantAccess: grantAccess)
        .focused($isListFocused)
        .inspector(isPresented: $window.isInspectorPresented) {
          InspectorView(window: window)
            .inspectorColumnWidth(min: 260, ideal: 300, max: 420)
        }
    }
    .navigationTitle(window.title)
    .navigationSubtitle(window.subtitle)
    .toolbar { toolbar }
    .searchable(
      text: $window.searchText,
      isPresented: $window.isSearching,
      placement: .toolbar,
      prompt: "Search"
    )
    // Each of these takes away what had the keyboard, or brings episodes that should have it.
    .onAppear { focusEpisodes() }
    .onChange(of: window.library.libraryStatus == .loaded) { focusEpisodes() }
    .onChange(of: window.presentation) { focusEpisodes() }
    .onChange(of: window.isPalettePresented) { _, isPresented in
      if !isPresented { focusEpisodes() }
    }
    .onChange(of: window.item) { sidebarSelectionChanged() }
    .overlay(alignment: .top) {
      if window.isPalettePresented {
        ZStack(alignment: .top) {
          // Keeps the glass legible over the episodes. Clicking it puts the palette away.
          Rectangle()
            .fill(.black.opacity(contrast == .increased ? 0.3 : 0.12))
            .ignoresSafeArea()
            .onTapGesture { window.isPalettePresented = false }
            .accessibilityHidden(true)
          PaletteView(window: window)
            .padding(.top, 64)
        }
      }
    }
    .animation(reduceMotion ? nil : .snappy(duration: 0.18), value: window.isPalettePresented)
  }

  /// As in the Finder, gives the keyboard to what a click in the sidebar shows, so that ⌘A selects
  /// it. With the arrow keys, the keyboard stays in the sidebar.
  private func sidebarSelectionChanged() {
    switch NSApp.currentEvent?.type {
    case .leftMouseDown, .leftMouseDragged, .leftMouseUp, .pressure: focusEpisodes()
    default: break
    }
  }

  /// Gives the keyboard to the list or table, once the update that adds it is done.
  private func focusEpisodes() {
    isListFocused = false
    Task { isListFocused = true }
  }

  @ToolbarContentBuilder private var toolbar: some ToolbarContent {
    ToolbarItem(placement: .principal) {
      Picker("View", selection: $window.presentation) {
        Text("List").tag(WindowModel.Presentation.grouped)
        Text("Table").tag(WindowModel.Presentation.table)
      }
      .pickerStyle(.segmented)
      .help("Show episodes in a list with artwork, or in columns that sort")
    }
    ToolbarItem(placement: .primaryAction) {
      if window.item == .destination {
        Button("Delete", systemImage: "trash") { window.deleteButtonTapped() }
          .disabled(!window.canDelete)
          .help("Delete the selected episodes from “\(window.title)” (⌘⌫)")
      } else {
        TransferButton(window: window)
      }
    }
    if #available(macOS 26, *) { ToolbarSpacer(.fixed) }
    ToolbarItem(placement: .primaryAction) {
      Button("Inspector", systemImage: "info.circle") { window.isInspectorPresented.toggle() }
        .help("Show or hide the inspector (⌃⌘I)")
    }
  }
}

/// The window’s main action, with how many episodes it copies.
private struct TransferButton: View {
  var window: WindowModel

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    let count = window.selectedEpisodes.count
    Button {
      Task { await window.transferButtonTapped() }
    } label: {
      Text(count == 0 ? String(localized: "Transfer") : String(localized: "Transfer \(count)"))
        .monospacedDigit()
        .contentTransition(.numericText(value: Double(count)))
        .padding(.horizontal, 4)
    }
    .prominentButtonStyle()
    .disabled(!window.canTransfer)
    .help(window.transferHelp)
    .animation(.change(reducingMotion: reduceMotion), value: count)
  }
}

/// The window’s alerts, confirmations and folder panel.
private struct Dialogs: ViewModifier {
  @Bindable var window: WindowModel

  func body(content: Content) -> some View {
    content
      .fileImporter(
        isPresented: $window.isChoosingDestination,
        allowedContentTypes: [.folder]
      ) { result in
        Task { await window.destinationChosen(result) }
      }
      .fileDialogMessage(
        window.episodesAwaitingDestination.isEmpty
          ? String(localized: "Choose the folder or device to copy episodes to.")
          : String(
            localized:
              "Choose where to copy \(WindowModel.count(window.episodesAwaitingDestination.count, "episode"))."
          )
      )
      .fileDialogConfirmationLabel(
        window.episodesAwaitingDestination.isEmpty
          ? String(localized: "Choose") : String(localized: "Transfer")
      )
      // The panel would otherwise open where the last one did, which can be the Podcasts library.
      .fileDialogDefaultDirectory(window.suggestedDestination)
      .confirmationDialog(
        window.deletionTitle,
        isPresented: $window.deletion.isPresented,
        presenting: window.deletion
      ) { episodes in
        Button("Delete", role: .destructive) {
          Task { await window.deletionConfirmed(episodes) }
        }
        Button("Cancel", role: .cancel) {}
      } message: { _ in
        Text(window.deletionMessage)
      }
      .alert(
        window.alert?.title ?? "",
        isPresented: $window.alert.isPresented,
        presenting: window.alert
      ) { _ in
        Button("OK") {}
      } message: { alert in
        Text(alert.message)
      }
  }
}
