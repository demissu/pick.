# pick.

**Find the RAWs that matter.**

A minimal, native macOS utility that finds and copies the RAW files you actually need.

Built for photographers. Designed to stay out of the way.

## Why pick.

You have hundreds of RAW files, but only a handful of selected JPEGs.

Instead of searching for each original manually, give pick. your selected filenames. It finds the matching RAW files and copies them into a destination folder.

Less searching. More editing.

## Features

- Exact, case-insensitive filename matching
- Recursive folder and SD card scanning
- TXT and CSV filename import
- Drag-and-drop support
- Manual duplicate resolution
- SHA-256 file integrity verification
- Safe copying without overwriting existing files
- Detailed transfer reports
- Native Light and Dark Mode
- Completely offline operation

## How it works

1. Choose your source folder.
2. Paste or import your selected filenames.
3. Choose a destination folder.
4. Match your RAW files.
5. Review and copy.

Your originals remain untouched.

## Download

[Download the latest release](https://github.com/demissu/pick./releases/latest)

- macOS 14.0 or later
- Apple Silicon
- Free and open source

Open the DMG and drag pick. into your Applications folder.

The current release is ad-hoc signed and is not notarized by Apple.

## Supported formats

`ARW` `CR2` `CR3` `NEF` `NRW` `RAF` `DNG` `ORF` `RW2` `PEF` `SRW` `RWL` `3FR` `FFF` `IIQ`

## Privacy by design

No accounts.  
No analytics.  
No telemetry.  
No internet connection required.

Your files never leave your Mac.

## Built with

Swift · SwiftUI · AppKit · CryptoKit · Geist Mono

No third-party runtime dependencies.

## Build from source

```bash
git clone https://github.com/demissu/pick..git
cd pick.
xcodegen generate
open pick.xcodeproj
```

Requires Xcode and XcodeGen.

## License

Released under the MIT License.

Geist Mono is licensed under the SIL Open Font License 1.1.

---

Designed and developed by [Furkan Eldem](https://github.com/demissu).

Made for photographers, by a photographer.
