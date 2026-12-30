import PodcastTransferCore
import PodcastTransferFeature
import SwiftUI

/// ⌘K: type to jump to a show or an episode.
struct PaletteView: View {
  var window: WindowModel

  @State private var query = ""
  @State private var highlighted: PaletteItem.ID?
  /// The highlight slides from row to row.
  @Namespace private var highlight
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    let results = window.paletteResults(for: query)
    // The first result, until the arrow keys choose another.
    let current = results.first { $0.id == highlighted } ?? results.first
    VStack(spacing: 0) {
      HStack(spacing: 10) {
        Image(systemName: "magnifyingglass")
          .font(.title3)
          .foregroundStyle(.secondary)
          .accessibilityHidden(true)
        PaletteField(
          text: $query,
          prompt: String(localized: "Jump to a show or episode"),
          onMove: { move($0, from: current, in: results) },
          onSubmit: { if let current { window.paletteItemChosen(current.item) } },
          onCancel: { window.isPalettePresented = false }
        )
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 12)
      if !results.isEmpty {
        Divider()
        ScrollViewReader { proxy in
          ScrollView {
            LazyVStack(spacing: 2) {
              ForEach(results) { result in
                PaletteRow(
                  result: result,
                  artwork: artwork(for: result.item),
                  isHighlighted: result.id == current?.id,
                  highlight: highlight
                )
                .id(result.id)
                .onTapGesture { window.paletteItemChosen(result.item) }
              }
            }
            .padding(6)
            .animation(reduceMotion ? nil : .snappy(duration: 0.18), value: current?.id)
          }
          .frame(maxHeight: 380)
          .fixedSize(horizontal: false, vertical: true)
          .onChange(of: highlighted) { _, id in
            if let id { proxy.scrollTo(id) }
          }
        }
      } else {
        Divider()
        Text("Nothing matches “\(query)”")
          .foregroundStyle(.secondary)
          .padding(16)
          .frame(maxWidth: .infinity)
      }
    }
    .frame(width: 560)
    .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: results.count)
    .panelGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    .onChange(of: query) { highlighted = nil }
    .onChange(of: current?.id) { window.paletteHighlightChanged(to: current?.item) }
    .transition(
      reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.97, anchor: .top))
    )
    .accessibilityAddTraits(.isModal)
  }

  private func move(_ offset: Int, from current: PaletteResult?, in results: [PaletteResult]) {
    guard let index = results.firstIndex(where: { $0.id == current?.id }) else { return }
    highlighted = results[min(max(index + offset, 0), results.count - 1)].id
  }

  private func artwork(for item: PaletteItem) -> ArtworkSource? {
    switch item.target {
    case .sidebar(.show(let id)):
      window.library.shows.first { $0.id == id }.map { ArtworkSource($0) }
    case .sidebar: nil
    case .episode(let episode): ArtworkSource(episode)
    }
  }
}

private struct PaletteRow: View {
  var result: PaletteResult
  var artwork: ArtworkSource?
  var isHighlighted: Bool
  var highlight: Namespace.ID

  var body: some View {
    let item = result.item
    HStack(spacing: 10) {
      if let artwork {
        ArtworkView(source: artwork, size: 24)
      } else {
        Image(systemName: item.target == .sidebar(.destination) ? "externaldrive" : "square.stack")
          .foregroundStyle(isHighlighted ? AnyShapeStyle(.white) : AnyShapeStyle(.tint))
          .frame(width: 24)
      }
      VStack(alignment: .leading, spacing: 1) {
        Text(highlightedName)
        if let context = item.context {
          Text(context)
            .font(.caption)
            .foregroundStyle(secondary(.secondary))
        }
      }
      Spacer(minLength: 8)
      Text(item.kind)
        .font(.caption)
        .foregroundStyle(secondary(.tertiary))
    }
    .lineLimit(1)
    .padding(.horizontal, 10)
    .padding(.vertical, 6)
    .foregroundStyle(isHighlighted ? .white : .primary)
    .background {
      if isHighlighted {
        // As in the list, this is darker than the accent color, so white text is easy to read on it.
        RoundedRectangle(cornerRadius: 8, style: .continuous)
          .fill(Color(nsColor: .selectedContentBackgroundColor))
          .matchedGeometryEffect(id: "highlight", in: highlight)
      }
    }
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(isHighlighted ? [.isButton, .isSelected] : .isButton)
  }

  private func secondary(_ style: HierarchicalShapeStyle) -> AnyShapeStyle {
    isHighlighted ? AnyShapeStyle(.white) : AnyShapeStyle(style)
  }

  private var highlightedName: AttributedString {
    var name = AttributedString()
    let matched = Set(result.offsets)
    for (offset, character) in result.item.name.enumerated() {
      var piece = AttributedString(String(character))
      if matched.contains(offset) { piece.inlinePresentationIntent = .stronglyEmphasized }
      name += piece
    }
    return name
  }
}
