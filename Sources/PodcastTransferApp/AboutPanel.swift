import AppKit
import PodcastTransferCore

/// The standard About panel. Its credits hold the support link, what the app does with data, and
/// the packages it’s built with. The MIT License asks for its notice to go with every copy.
@MainActor enum AboutPanel {
  static func show(_ info: AboutInfo) {
    NSApp.orderFrontStandardAboutPanel(options: [.credits: credits(for: info)])
    NSApp.activate()
  }

  static func credits(for info: AboutInfo) -> NSAttributedString {
    let credits = Credits()
    credits.add(info.tagline + "\n")
    credits.add(String(localized: "Website"), link: info.homepageURL?.absoluteString)
    for link in info.supportLinks {
      credits.add("  ·  ")
      credits.add(link.title, link: link.url.absoluteString)
    }
    if !info.author.isEmpty { credits.add("\n" + String(localized: "Made by \(info.author)")) }

    credits.add("\n\n" + String(localized: "Privacy") + "\n", .heading)
    if !info.dataAccessNote.isEmpty { credits.add(info.dataAccessNote + "\n") }
    credits.add(
      String(
        localized:
          "It shares anonymous usage data through TelemetryDeck, such as which buttons are used and how transfers end. No personal data or episode content is sent."
      ) + "\n"
    )
    credits.add(
      String(localized: "TelemetryDeck Privacy"),
      link: "https://telemetrydeck.com/privacy/"
    )
    credits.add("  ·  ")
    credits.add(
      String(localized: "Privacy FAQ"),
      link: "https://telemetrydeck.com/docs/guides/privacy-faq/"
    )

    credits.add("\n\n" + String(localized: "Acknowledgements") + "\n", .heading)
    for package in info.acknowledgements {
      credits.add(package.name, link: package.url?.absoluteString)
      credits.add("\n")
      if !package.copyright.isEmpty { credits.add(package.copyright + "\n", .small) }
    }
    credits.add("\n" + String(localized: "The MIT License") + "\n", .heading)
    credits.add(mitLicense, .small)

    let build = [info.buildIdentifier, info.gitSHA].filter { !$0.isEmpty }
    if !build.isEmpty {
      credits.add("\n\n" + String(localized: "Build \(build.joined(separator: ", "))"), .small)
    }
    return credits.text
  }

  private static let mitLicense = """
    Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
    """
}

/// Centered text in the About panel’s sizes.
@MainActor private struct Credits {
  enum Style {
    case body
    case heading
    case small
  }

  let text = NSMutableAttributedString()

  func add(_ string: String, _ style: Style = .body, link: String? = nil) {
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    paragraph.paragraphSpacing = 3
    let size = NSFont.smallSystemFontSize
    let font: NSFont =
      switch style {
      case .body: .systemFont(ofSize: size)
      case .heading: .boldSystemFont(ofSize: size)
      case .small: .systemFont(ofSize: size - 1)
      }
    var attributes: [NSAttributedString.Key: Any] = [
      .font: font,
      .foregroundColor: style == .small ? NSColor.secondaryLabelColor : .labelColor,
      .paragraphStyle: paragraph,
    ]
    if let link { attributes[.link] = link }
    text.append(NSAttributedString(string: string, attributes: attributes))
  }
}
