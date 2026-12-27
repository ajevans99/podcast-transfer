<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/marketing/app-icon-dark.png">
    <img src="docs/marketing/app-icon.png" alt="Podcast Transfer’s icon: a white figure whose body is a USB drive, on orange circles" width="128" height="128">
  </picture>
</p>

# Podcast Transfer

Copy your Apple Podcasts downloads to any folder or device.

Podcast Transfer is a Mac app that finds the episodes you’ve downloaded in Apple Podcasts and copies
the ones you choose to an MP3 player, a network drive, a backup disk, or any other folder.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/marketing/screenshot-dark.png">
    <img src="docs/marketing/screenshot-light.png" alt="Podcast Transfer’s window, with shows in the sidebar, episodes in a list, and details in the inspector">
  </picture>
</p>

## Install

Podcast Transfer requires macOS 14 or later, and Apple Podcasts with downloaded episodes.
[Download the latest release](https://github.com/ajevans99/podcast-transfer/releases/latest), open
it, and drag Podcast Transfer to Applications. Or install it with [Homebrew](https://brew.sh):

```sh
brew install --cask ajevans99/tap/podcast-transfer
```

If you already have the app from a download, add `--force` to replace that copy. Your settings stay.

macOS protects your Podcasts library, so the app asks for access the first time you open it. Click
Grant Access, then click Grant Access again in the panel that opens, without choosing another folder.

## Use

- **Find episodes** in the sidebar, all together or by show. Search with ⌘F, or jump to a show or
  episode with ⌘K. View episodes as a list with artwork, or as a table that sorts by any column.
- **Choose a destination** in the sidebar: a folder, or a device that’s connected to your Mac. The app
  remembers it.
- **Transfer** the episodes you select. Each show gets its own folder, and episodes that are already
  there are skipped. The status bar shows the progress, then what was copied and why anything wasn’t.
  Episodes are copied in the order you see them, which is also the order that many players play them
  in. For the oldest first, sort the table by date.
- **See what’s there** by selecting the destination in the sidebar. You can delete episodes from it
  and eject the disk it’s on. Your Podcasts library never changes.
- **Get details** on an episode in the inspector. Double-click the episode or press ⌃⌘I.

Podcast Transfer copies audio files unchanged. From `.movpkg` downloads, it extracts the audio as M4A
without re-encoding it or copying the video. It assembles complete, unprotected audio and supported
cached interstitial audio on your Mac. If a package is incomplete or isn’t supported, the app tells
you and copies the rest.

## Keyboard shortcuts

| Shortcut | Action |
| --- | --- |
| ⌘↩ | Transfer the selected episodes |
| ⌘A, ⇧⌘A | Select all, deselect all |
| ⌘F | Search |
| ⌘K | Jump to a show or episode |
| ⌘1, ⌘2 | View as a list, view as a table |
| ⌃⌘I | Show or hide the inspector |
| ⌃⌘S | Show or hide the sidebar |
| ⌘R | Refresh |
| ⇧⌘R | Show the selected episodes in the Finder |
| ⇧⌘D | Choose a destination |
| ⌘E | Eject the destination’s disk |
| ⌘⌫ | Delete the selected episodes from the destination |

## Privacy

- Podcast Transfer reads your Podcasts library to find downloaded episodes. The library is in
  `~/Library/Group Containers/243LU875E5.groups.com.apple.podcasts`.
- It doesn’t upload episodes, or details about them.
- It may send anonymous usage signals, such as which buttons are used and how transfers end, through
  [TelemetryDeck](https://telemetrydeck.com/privacy/).

## Build from source

1. Install XcodeGen if you don’t have it: `brew install xcodegen`
2. Generate the Xcode project and open it:

   ```
   make xcodegen
   open App/PodcastTransfer.xcodeproj
   ```

3. Run the `PodcastTransfer` scheme.

To test, run `make test`. The tests include snapshots of the views, which depend on the version of
macOS they were recorded on. To record them again, run `SNAPSHOT_TESTING_RECORD=all make test` once,
then `make test`.

Before you commit, run `make format` and `make lint`.

## Project structure

- `PodcastTransferCore`: the models, and clients that read the Podcasts library, copy episodes, and
  manage the destination and its disk
- `PodcastTransferFeature`: the app’s and each window’s behavior
- `PodcastTransferTelemetry`: a telemetry client that uses TelemetryDeck
- `PodcastTransferUI`: the SwiftUI views and menus
- `PodcastTransferApp`: the app itself, and its About panel and Help menu
- `App`: the Xcode project’s settings, the icon (`AppIcon.icon`, which opens in Icon Composer), and
  the accent color

## Dependencies

- [swift-dependencies](https://github.com/pointfreeco/swift-dependencies)
- [swift-sharing](https://github.com/pointfreeco/swift-sharing)
- [GRDB](https://github.com/groue/GRDB.swift), to read the Podcasts library
- [TelemetryDeck](https://github.com/TelemetryDeck/SwiftSDK)
- [swift-snapshot-testing](https://github.com/pointfreeco/swift-snapshot-testing), for tests
