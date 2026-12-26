import SwiftUI

/// The first launch, before the app can read the Podcasts library.
struct WelcomeView: View {
  var grantAccess: () -> Void

  var body: some View {
    VStack(spacing: 0) {
      Image(nsImage: NSApp.applicationIconImage)
        .resizable()
        .frame(width: 128, height: 128)
        .accessibilityHidden(true)
      Text("Podcast Transfer")
        .font(.largeTitle.weight(.semibold))
        .padding(.top, 8)
      Text("Copy the episodes you’ve downloaded in Apple Podcasts to any folder or device.")
        .font(.title3)
        .foregroundStyle(.secondary)
        .padding(.top, 6)
      Button("Grant Access…", action: grantAccess)
        .prominentButtonStyle()
        .controlSize(.large)
        .keyboardShortcut(.defaultAction)
        .padding(.top, 28)
      Text(
        "macOS protects your Podcasts library, so Podcast Transfer needs your permission to read it. You only do this once."
      )
      .font(.callout)
      .foregroundStyle(.secondary)
      .frame(maxWidth: 380)
      .padding(.top, 16)
    }
    .multilineTextAlignment(.center)
    .fixedSize(horizontal: false, vertical: true)
    .padding(40)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    // Reading the library can work without this, such as with Full Disk Access.
    .modifier(DelayedAppearance())
    .background { ContentBackground().ignoresSafeArea() }
    .navigationTitle("Podcast Transfer")
    .clearToolbarBackground()
  }
}
