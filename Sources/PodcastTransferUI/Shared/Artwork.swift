import AppKit
import ImageIO
import PodcastTransferCore
import PodcastTransferFeature
import QuickLookThumbnailing
import SwiftUI

/// Where to look for artwork, in order: files or web pages with an image, then an audio file that
/// may have one inside.
struct ArtworkSource: Hashable, Sendable {
  var images: [URL] = []
  var audioFile: URL?

  init(_ episode: PodcastEpisode) {
    images = [episode.artworkURL, episode.podcastArtworkURL].compactMap { $0 }
    audioFile = episode.isPackage ? nil : episode.fileURL
  }

  init(_ show: Show) {
    images = [show.artworkURL].compactMap { $0 }
  }
}

/// Loads artwork, keeping what it has loaded at the size it’s shown.
@MainActor
final class ArtworkLoader {
  /// The longest side to keep, in pixels. A show’s original artwork can be 3000 across.
  enum Size: Int {
    case thumbnail = 96
    case full = 640
  }

  private struct Key: Hashable {
    var source: ArtworkSource
    var size: Size
  }

  private var images: [Key: NSImage] = [:]
  private var loads: [Key: Task<CGImage?, Never>] = [:]
  /// Artwork for snapshots, which can’t wait for it to load.
  private let samples: [URL: NSImage]

  init(samples: [URL: NSImage] = [:]) {
    self.samples = samples
  }

  /// Artwork that’s ready now, so a row that comes back into view doesn’t flicker.
  func loadedImage(for source: ArtworkSource, size: Size) -> NSImage? {
    images[Key(source: source, size: size)]
      ?? source.images.lazy.compactMap { self.samples[$0] }.first
  }

  func image(for source: ArtworkSource, size: Size) async -> NSImage? {
    if let image = loadedImage(for: source, size: size) { return image }
    let key = Key(source: source, size: size)
    let load = loads[key] ?? Task { await source.load(maxPixelSize: size.rawValue) }
    loads[key] = load
    let loaded = await load.value
    loads[key] = nil
    guard let loaded else { return nil }
    let image = NSImage(cgImage: loaded, size: .zero)
    images[key] = image
    return image
  }
}

extension ArtworkSource {
  fileprivate func load(maxPixelSize: Int) async -> CGImage? {
    for url in images {
      if let image = await Self.image(at: url, maxPixelSize: maxPixelSize) { return image }
    }
    guard let audioFile else { return nil }
    let request = QLThumbnailGenerator.Request(
      fileAt: audioFile,
      size: CGSize(width: maxPixelSize, height: maxPixelSize),
      scale: 1,
      representationTypes: .thumbnail
    )
    return try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).cgImage
  }

  private static func image(at url: URL, maxPixelSize: Int) async -> CGImage? {
    let data =
      url.isFileURL ? try? Data(contentsOf: url) : try? await URLSession.shared.data(from: url).0
    guard let data, let source = CGImageSourceCreateWithData(data as CFData, nil) else {
      return nil
    }
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
    ]
    return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
  }
}

extension EnvironmentValues {
  @Entry var artworkLoader: ArtworkLoader?
}

/// Square artwork, or a placeholder until there is some.
struct ArtworkView: View {
  var source: ArtworkSource
  var size: CGFloat
  var quality = ArtworkLoader.Size.thumbnail

  @Environment(\.artworkLoader) private var loader
  @State private var loaded: (source: ArtworkSource, image: NSImage)?

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: min(size * 0.16, 12), style: .continuous)
    ZStack {
      if let image {
        Image(nsImage: image)
          .resizable()
          .scaledToFill()
          .transition(.opacity)
      } else {
        Rectangle().fill(.quaternary)
        Image(systemName: "waveform")
          .font(.system(size: size * 0.4))
          .foregroundStyle(.secondary)
      }
    }
    .frame(width: size, height: size)
    .clipShape(shape)
    .overlay { shape.strokeBorder(.primary.opacity(0.1), lineWidth: 0.5) }
    .task(id: source) {
      guard image == nil, let new = await loader?.image(for: source, size: quality) else { return }
      withAnimation(.easeIn(duration: 0.15)) { loaded = (source, new) }
    }
    .accessibilityHidden(true)
  }

  private var image: NSImage? {
    if let loaded, loaded.source == source { return loaded.image }
    return loader?.loadedImage(for: source, size: quality)
  }
}
