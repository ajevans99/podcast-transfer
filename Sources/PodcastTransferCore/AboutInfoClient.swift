import Dependencies
import Foundation

public struct AboutInfo: Sendable, Equatable {
  public struct SupportLink: Identifiable, Sendable, Equatable {
    public var title: String
    public var url: URL

    public var id: String { url.absoluteString }

    public init(title: String, url: URL) {
      self.title = title
      self.url = url
    }
  }

  /// An open source package the app is built with.
  public struct Acknowledgement: Identifiable, Sendable, Equatable {
    public var name: String
    public var url: URL?
    /// Who holds the copyright, and the license when it isn’t MIT.
    public var copyright: String

    public var id: String { name }

    public init(name: String, url: URL?, copyright: String = "") {
      self.name = name
      self.url = url
      self.copyright = copyright
    }
  }

  public var bundleDisplayName: String
  public var version: String
  public var buildNumber: String
  public var tagline: String
  public var author: String
  public var homepageURL: URL?
  public var supportLinks: [SupportLink]
  public var dataAccessNote: String
  public var gitSHA: String
  public var gitTag: String
  public var buildIdentifier: String
  public var acknowledgements: [Acknowledgement]

  public init(
    bundleDisplayName: String,
    version: String,
    buildNumber: String,
    tagline: String,
    author: String,
    homepageURL: URL?,
    supportLinks: [SupportLink],
    dataAccessNote: String,
    gitSHA: String,
    gitTag: String,
    buildIdentifier: String,
    acknowledgements: [Acknowledgement]
  ) {
    self.bundleDisplayName = bundleDisplayName
    self.version = version
    self.buildNumber = buildNumber
    self.tagline = tagline
    self.author = author
    self.homepageURL = homepageURL
    self.supportLinks = supportLinks
    self.dataAccessNote = dataAccessNote
    self.gitSHA = gitSHA
    self.gitTag = gitTag
    self.buildIdentifier = buildIdentifier
    self.acknowledgements = acknowledgements
  }

  public static let preview = AboutInfo(
    bundleDisplayName: "Podcast Transfer",
    version: "0.0.0",
    buildNumber: "0",
    tagline: "Transfer your Apple Podcasts downloads to any folder.",
    author: "",
    homepageURL: URL(string: "https://ajevans.dev/podcast-transfer"),
    supportLinks: [
      .init(
        title: "Support Development",
        url: URL(string: "https://github.com/sponsors/ajevans99")!
      )
    ],
    dataAccessNote: "",
    gitSHA: "",
    gitTag: "",
    buildIdentifier: "",
    acknowledgements: Acknowledgement.all
  )
}

extension AboutInfo.Acknowledgement {
  /// The packages in the app, and the one its tests use.
  public static let all: [Self] = [
    .init(
      name: "swift-dependencies",
      url: URL(string: "https://github.com/pointfreeco/swift-dependencies"),
      copyright: "Copyright (c) 2022 Point-Free, Inc."
    ),
    .init(
      name: "swift-sharing",
      url: URL(string: "https://github.com/pointfreeco/swift-sharing"),
      copyright: "Copyright (c) 2024 Point-Free, Inc."
    ),
    .init(
      name: "swift-snapshot-testing",
      url: URL(string: "https://github.com/pointfreeco/swift-snapshot-testing"),
      copyright: "Copyright (c) 2019 Point-Free, Inc."
    ),
    .init(
      name: "GRDB.swift",
      url: URL(string: "https://github.com/groue/GRDB.swift"),
      copyright: "Copyright (C) 2015-2025 Gwendal Roué"
    ),
    .init(
      name: "TelemetryDeck Swift SDK",
      url: URL(string: "https://github.com/TelemetryDeck/SwiftSDK"),
      copyright: "Copyright (c) 2020 Daniel Jilg"
    ),
    .init(
      name: "Swift Collections",
      url: URL(string: "https://github.com/apple/swift-collections"),
      copyright: "Copyright (c) Apple Inc. and the Swift project authors. "
        + "Apache License 2.0 with Runtime Library Exception."
    ),
  ]
}

public struct AboutInfoClient: Sendable {
  public var load: @Sendable () -> AboutInfo

  public init(load: @escaping @Sendable () -> AboutInfo) {
    self.load = load
  }
}

extension AboutInfoClient: DependencyKey {
  public static let liveValue = AboutInfoClient(
    load: {
      let bundle = Bundle.main

      func string(_ key: String) -> String {
        bundle.object(forInfoDictionaryKey: key) as? String ?? ""
      }

      let bundleDisplayName =
        (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
        ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
        ?? "Podcast Transfer"

      let version =
        (bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "0.0.0"
      let buildNumber = (bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "0"
      let tagline =
        string("PodcastTransferTagline").isEmpty
        ? "Transfer your Apple Podcasts downloads to any folder."
        : string("PodcastTransferTagline")

      let homepageURL = URL(string: string("PodcastTransferHomepageURL"))

      let supportLinks: [AboutInfo.SupportLink] = {
        let title =
          string("PodcastTransferSupportTitle").isEmpty
          ? "Support Development"
          : string("PodcastTransferSupportTitle")

        guard let url = URL(string: string("PodcastTransferSupportURL")) else {
          return []
        }

        return [
          .init(title: bundle.localizedString(forKey: title, value: title, table: nil), url: url)
        ]
      }()

      return AboutInfo(
        bundleDisplayName: bundleDisplayName,
        version: version,
        buildNumber: buildNumber,
        tagline: bundle.localizedString(forKey: tagline, value: tagline, table: nil),
        author: string("PodcastTransferAuthor"),
        homepageURL: homepageURL,
        supportLinks: supportLinks,
        dataAccessNote: bundle.localizedString(
          forKey: string("PodcastTransferDataAccessNote"),
          value: string("PodcastTransferDataAccessNote"),
          table: nil
        ),
        gitSHA: string("PodcastTransferGitSHA"),
        gitTag: string("PodcastTransferGitTag"),
        buildIdentifier: string("PodcastTransferBuildIdentifier"),
        acknowledgements: AboutInfo.Acknowledgement.all
      )
    }
  )

  public static let previewValue = AboutInfoClient(load: { .preview })
}

extension DependencyValues {
  public var aboutInfoClient: AboutInfoClient {
    get { self[AboutInfoClient.self] }
    set { self[AboutInfoClient.self] = newValue }
  }
}
