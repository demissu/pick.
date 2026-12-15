# pick.

**Find the RAWs that matter.**

pick. is a minimal, offline macOS utility for photographers. It will match client-selected JPEG filenames to original RAW files on SD cards or local folders and copy matching RAW files to a chosen destination.

## Phase 03

This phase provides the complete offline matching, ambiguity resolution, and verified copy workflow:

- source and destination directory selection
- source folder drag-and-drop
- editable JPEG filename input with normalized, unique counting
- TXT and CSV import, including quoted fields and filename headers
- recursive, cancellable RAW scanning across nested source directories
- exact, case-insensitive JPEG-basename to RAW-basename matching
- matched, missing, and ambiguous results with deterministic ordering
- result filtering, scan warnings, and matched file-size totals
- manual ambiguous-candidate resolution
- collision-aware transfer planning with capacity and path validation
- staged, cancellable RAW copying with streaming SHA-256 verification
- local TXT/CSV transfer reports and Finder integration
- sandbox-compatible, session-only filesystem access

Ambiguous candidates are never selected automatically. Copies never overwrite destination files, and source files are never moved, renamed, deleted, or modified.

## Transfer safety

Each RAW is copied to an operation-owned temporary file in the destination filesystem. pick. flushes the staging file, verifies its size and SHA-256 digest, preserves the source modification date, then publishes the final filename. Existing identical files are reported as already present; different files are reported as conflicts. Only temporary files created by the current operation are cleaned up.

Partial transfers require explicit confirmation whenever files are missing, unresolved, conflicting, or invalid. Successfully completed copies remain in place if a later file fails or the operation is cancelled.

## Requirements

- macOS 14 or later
- Xcode with the macOS 14 SDK or later
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)
- Apple Silicon or Intel Mac supported by macOS 14

## Generate and open

From the repository root:

```sh
xcodegen generate
open pick.xcodeproj
```

Or open the generated project directly when it is already present:

```sh
open pick.xcodeproj
```

Select the `pick` scheme in Xcode and run the app.

## Typography

No licensed Geist Mono font asset is included or available locally in this project. The app uses the native macOS monospaced system font as an explicit fallback. A licensed Geist Mono asset can be added under `Resources` in a future phase.

## Privacy

Selected filesystem paths are held only in application memory for the current session. pick. does not persist security-scoped bookmarks or other sensitive path data.

## License

MIT — see [LICENSE](LICENSE).

