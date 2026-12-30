# Localization

The distributable macOS application uses a single main-bundle string catalog in
`App/Resources/Localizable.xcstrings`. XcodeGen already includes Resources in the
application's resource build phase. SwiftUI literal labels use the main bundle,
and dynamic/AppKit messages use `String(localized:)` or an explicit main-bundle
lookup. SwiftPM's command-line preview/test target falls back to the English keys;
the generated macOS application is the localization verification target.

Supported locales: English plus Spanish (`es`), German (`de`), French (`fr`),
Japanese (`ja`), and Simplified Chinese (`zh-Hans`). The app language follows
macOS's Languages & Region settings or per-app language setting. Number, byte
count, date and duration formatting use the existing Foundation formatters.

## Review checklist

- First launch, folder-access panel and accessibility labels.
- Library, search, sidebar, list/table, inspector, menu commands, keyboard
  shortcuts, command palette (including VoiceOver announcements), and About.
- Choose, disconnect, eject and reconnect a destination; transfer zero/one/many
  episodes, including partial failures; confirm deletion from the destination.
- Check 720×420 minimum window, long translations and long podcast titles,
  especially toolbar width and the single-line status bar.
- Keep real podcast metadata, file names, disk names, output folder names,
  extensions, URLs, telemetry identifiers, and legal license text unchanged.
  The longstanding missing-show metadata fallback remains unchanged since
  it can influence output folder names.
- macOS and underlying framework errors use the system's localizedDescription;
  the project's own transfer and extraction errors are translated.
- Review with a native speaker before publishing each locale.

The draft storefront copy is in [storefront.md](storefront.md). Podcast
Transfer currently documents GitHub/Homebrew distribution. These drafts do not
claim an existing App Store listing, and no distribution settings or metadata
are changed by this localization.

## Verify

Run `make xcodegen` and `make build-ci` on macOS. CI validates actual
compiled language resources in the built app using
`Scripts/check-localizations.sh`. Then launch the generated app in each
language (Xcode scheme Application Language or macOS per-app language). Run
`make test` to check English transfer behavior and existing snapshots.
