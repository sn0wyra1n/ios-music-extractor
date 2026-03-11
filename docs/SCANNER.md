# iOSMusicExtractorScanner CLI

This CLI is the external scanner used by `ExternalCommandLibraryScanService`.
It outputs JSON to stdout in scan modes.

## Modes

- `--mode backup`:
  - scans Finder backup artifacts and emits JSON track payload.
- `--mode auto`:
  - currently same behavior as backup mode.
- `--mode diagnose`:
  - verification mode; inspects selected backup and prints diagnostics to stderr.
- `--mode device`:
  - reserved scaffold for future direct paired-device extraction; currently falls back to backup.

## Diagnostic Mode

`--mode diagnose` performs these checks:

1. inspects selected Finder backup;
2. reports how many audio candidates are found in `Manifest.db`;
3. lists sample `relativePath` values that look media-related;
4. verifies whether resolved backup files appear to be valid audio assets;
5. prints a short summary indicating whether the backup likely contains synced music.

This mode intentionally does **not** assume synced iTunes music is present.

Run:

```bash
.build/debug/iOSMusicExtractorScanner --mode diagnose --sample-size 12
```

Optional backup targeting:

```bash
.build/debug/iOSMusicExtractorScanner --mode diagnose --backup-id <BACKUP_FOLDER_NAME> --sample-size 20
```

## JSON Schema (scan modes)

Schema file:

- `docs/scanner-payload.schema.json`

Top-level object:

- `tracks`: array of objects

Track object fields:

- `artist: string|null`
- `albumArtist: string|null`
- `album: string|null`
- `title: string|null`
- `trackNumber: integer|null`
- `discNumber: integer|null`
- `genre: string|null`
- `year: integer|null`
- `composer: string|null`
- `comments: string|null`
- `duration: number|null` (seconds)
- `bitrate: integer|null` (kbps when available)
- `fileExtension: string` (required)
- `sourcePath: string` (required absolute file path)

## Build and Run (macOS)

From the project root:

```bash
swift build --product iOSMusicExtractorScanner
```

Scan backup and emit JSON:

```bash
.build/debug/iOSMusicExtractorScanner --mode backup --pretty
```

## App Integration (`IPOD_SCANNER_COMMAND`)

Set environment variable before launching the app:

```bash
export IPOD_SCANNER_COMMAND=".build/debug/iOSMusicExtractorScanner --mode backup"
```

If launching from Xcode, set the same value in Scheme -> Run -> Arguments -> Environment Variables.

## Implemented vs Uncertain

Implemented:

- real external scanner target;
- backup-based discovery (`Manifest.db`) and candidate resolution;
- diagnostics for backup quality/coverage;
- direct-device extraction scaffold interface.

Still uncertain / pending:

- live extraction over MobileDevice/usbmuxd/AFC from a paired device;
- encrypted backup blob decryption support;
- full metadata fidelity (track/disc/bitrate) across all file/tag variants.
