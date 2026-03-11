# iOS Music Extractor

![Application screenshot](docs/screenshot.png)

`iOS Music Extractor` is a native macOS utility for extracting and exporting personal music libraries from legacy iOS devices such as iPod touch and iPhone.

It is intended for personal-use library recovery: connect a trusted device, inspect access with Diagnostic Scan, load the library into the app, and export tracks to a normal artist/album folder structure on your Mac.

## Supported Use Case

This project is for users who already own the music on the device and need a practical way to recover or reorganize a personal library from an older iOS device.

Typical use case:
- legacy iPod touch or iPhone
- locally synced music library
- export to standard folders on macOS
- preserve useful embedded metadata when available

## Recommended Workflow

1. `Diagnostic Scan`
2. `Load Library`
3. `Choose Export Folder`
4. `Export Selected` or `Export All`
5. `Clear temporary files`

## Processing Time

Loading and parsing the music library can take a noticeable amount of time, especially on older devices with large libraries. The application reads each track individually in order to reconstruct metadata and prepare the export structure.

For example, importing a library of around **1,850 tracks may take approximately 20–25 minutes** depending on the device and connection speed.

During this phase the application displays a live progress indicator showing the current track being processed.

## Main Features

- Native macOS app built with Swift and SwiftUI
- Direct device diagnostic flow for trusted, connected iOS devices
- Library table with sorting, filtering, search, and multi-selection
- Metadata reconstruction for common embedded tag formats, including older legacy cases
- Export to `Music/Artist/Album/Track.ext` folder structure
- Duplicate-safe export handling
- In-app diagnostic report, copy/export actions, and manual temporary-file cleanup

## Dependencies

Direct device access depends on the local Apple/mobile-device bridge tools commonly installed through `libimobiledevice` and `ifuse`.

Required tools in practice:
- `ifuse`
- `idevice_id`
- `ideviceinfo`
- `idevicepair`

If the tools are not installed, the application will still launch, but device detection and library extraction will not work.

## Installation

Install the required device bridge tools:

```bash
brew install libimobiledevice ifuse
```

You can verify that the device tools are working with:

```bash
idevice_id -l
```

## Download

Prebuilt macOS binaries are available in the **Releases** section.
Download the latest release, extract the archive and open the `.app` file.

## Build And Run

### Requirements

- macOS 13 or later
- Xcode 15+ or a recent Swift 5.10 toolchain
- `libimobiledevice` and `ifuse` installed locally for device access

### Build

```bash
git clone https://github.com/<user>/ios-music-extractor.git
cd ios-music-extractor
swift build --product iOSMusicExtractor
```

### Run

```bash
swift run iOSMusicExtractor
```

You can also open `Package.swift` in Xcode and run the app as a normal macOS application.

## Limitations

- macOS only
- Works only with devices that are connected, trusted, and readable through the local bridge layer
- Requires a USB-connected device trusted by the host Mac
- Device access behavior can vary by iOS version and available AFC exposure
- This is a focused extraction/export utility, not a sync tool
- Export relies on metadata embedded in the original audio files
- No playback, library write-back, cloud features, or DRM bypassing

## Intended Use

This software is intended for personal recovery/export of music the user already owns or already lawfully imported.

## Warranty

Provided under the MIT License, without warranty of any kind. Use at your own risk.
