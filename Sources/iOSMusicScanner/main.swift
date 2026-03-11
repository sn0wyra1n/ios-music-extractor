import AVFoundation
import Foundation
import SQLite3

private let audioExtensions = ["mp3", "m4a", "aac", "wav", "aif", "aiff", "alac"]

struct ScannerPayload: Encodable {
    let tracks: [ScannedTrack]
}

struct ScannedTrack: Encodable {
    let artist: String?
    let albumArtist: String?
    let album: String?
    let title: String?
    let trackNumber: Int?
    let discNumber: Int?
    let genre: String?
    let year: Int?
    let composer: String?
    let comments: String?
    let duration: Double?
    let bitrate: Int?
    let fileExtension: String
    let sourcePath: String
}

struct AudioCandidate {
    let fileID: String
    let relativePath: String
    let resolvedURL: URL
}

struct DiagnosticReport {
    let backupFolder: URL
    let audioCandidateCount: Int
    let mediaRelatedPathSamples: [String]
    let resolvedFileCount: Int
    let validAudioAssetCount: Int

    var likelyContainsSyncedLibrary: Bool {
        guard audioCandidateCount > 0 else { return false }
        let ratio = Double(validAudioAssetCount) / Double(max(audioCandidateCount, 1))
        return validAudioAssetCount >= 25 && ratio >= 0.4
    }

    var summary: String {
        if audioCandidateCount == 0 {
            return "No audio candidates found in backup manifest. This backup is unlikely to contain synced music files."
        }

        let ratio = Double(validAudioAssetCount) / Double(max(audioCandidateCount, 1))
        if likelyContainsSyncedLibrary {
            return String(format: "Backup likely contains a synced music library (valid audio assets: %d/%d, %.0f%%).", validAudioAssetCount, audioCandidateCount, ratio * 100)
        }

        return String(format: "Backup contains some media references, but audio coverage is limited (valid audio assets: %d/%d, %.0f%%). Direct paired-device extraction may be required.", validAudioAssetCount, audioCandidateCount, ratio * 100)
    }
}

enum ScannerMode: String {
    case auto
    case backup
    case device
    case diagnose
}

struct Config {
    var mode: ScannerMode = .auto
    var deviceID: String?
    var backupRoot: URL
    var backupID: String?
    var outputPretty: Bool = false
    var sampleSize: Int = 12

    static func `default`() -> Config {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let backupRoot = home
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Application Support", isDirectory: true)
            .appendingPathComponent("MobileSync", isDirectory: true)
            .appendingPathComponent("Backup", isDirectory: true)
        return Config(backupRoot: backupRoot)
    }
}

enum CLIError: LocalizedError {
    case invalidArgument(String)
    case backupNotFound(String)
    case sqliteError(String)
    case notImplemented(String)

    var errorDescription: String? {
        switch self {
        case .invalidArgument(let message):
            return message
        case .backupNotFound(let message):
            return message
        case .sqliteError(let message):
            return message
        case .notImplemented(let message):
            return message
        }
    }
}

protocol DirectDeviceScannerPath {
    func scan(deviceID: String?) throws -> [ScannedTrack]
    func preflightNotes(deviceID: String?) -> [String]
}

struct PlaceholderDirectDeviceScanner: DirectDeviceScannerPath {
    func scan(deviceID: String?) throws -> [ScannedTrack] {
        throw CLIError.notImplemented("Direct paired-device extraction is not implemented yet. Use --mode backup or --mode diagnose.")
    }

    func preflightNotes(deviceID: String?) -> [String] {
        [
            "Planned direct-device path scaffold is present.",
            "Next step: integrate with MobileDevice/usbmuxd pairing and AFC/MediaDomain traversal.",
            "Target input: local trusted pair record and connected device UDID\(deviceID.map { "=\($0)" } ?? "")."
        ]
    }
}

@main
struct IPodTouchMusicExporterScanner {
    static func main() {
        let directDevice = PlaceholderDirectDeviceScanner()

        do {
            let config = try parseArguments(Array(CommandLine.arguments.dropFirst()))

            switch config.mode {
            case .auto, .backup:
                let tracks = try scanFromBackup(config: config)
                try writeTrackPayload(tracks, pretty: config.outputPretty)
            case .device:
                fputs("[iOSMusicExtractorScanner] direct device mode requested\n", stderr)
                do {
                    let tracks = try directDevice.scan(deviceID: config.deviceID)
                    try writeTrackPayload(tracks, pretty: config.outputPretty)
                } catch {
                    fputs("[iOSMusicExtractorScanner] \(error.localizedDescription)\n", stderr)
                    fputs("[iOSMusicExtractorScanner] falling back to backup mode\n", stderr)
                    let tracks = try scanFromBackup(config: config)
                    try writeTrackPayload(tracks, pretty: config.outputPretty)
                }
            case .diagnose:
                let report = try diagnoseBackup(config: config)
                printDiagnosticReport(report)
                if !report.likelyContainsSyncedLibrary {
                    for line in directDevice.preflightNotes(deviceID: config.deviceID) {
                        fputs("[direct-path] \(line)\n", stderr)
                    }
                }
            }
        } catch {
            fputs("[iOSMusicExtractorScanner] error: \(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }
}

private func parseArguments(_ args: [String]) throws -> Config {
    var config = Config.default()
    var i = 0

    func requireValue(_ flag: String) throws -> String {
        let idx = i + 1
        guard idx < args.count else {
            throw CLIError.invalidArgument("Missing value for \(flag)")
        }
        return args[idx]
    }

    while i < args.count {
        let arg = args[i]

        switch arg {
        case "--mode":
            let value = try requireValue(arg)
            guard let mode = ScannerMode(rawValue: value.lowercased()) else {
                throw CLIError.invalidArgument("Invalid --mode value. Use: auto | backup | device | diagnose")
            }
            config.mode = mode
            i += 2
        case "--device-id":
            config.deviceID = try requireValue(arg)
            i += 2
        case "--backup-root":
            config.backupRoot = URL(fileURLWithPath: try requireValue(arg), isDirectory: true)
            i += 2
        case "--backup-id":
            config.backupID = try requireValue(arg)
            i += 2
        case "--sample-size":
            let value = try requireValue(arg)
            guard let parsed = Int(value), parsed > 0 else {
                throw CLIError.invalidArgument("--sample-size must be a positive integer")
            }
            config.sampleSize = parsed
            i += 2
        case "--pretty":
            config.outputPretty = true
            i += 1
        case "--help", "-h":
            printUsageAndExit()
        default:
            throw CLIError.invalidArgument("Unknown argument: \(arg)")
        }
    }

    return config
}

private func printUsageAndExit() -> Never {
    let text = """
Usage: iOSMusicExtractorScanner [options]

Options:
  --mode auto|backup|device|diagnose  Scanner mode (default: auto)
  --device-id <id>                    Device identifier (reserved for direct mode)
  --backup-root <path>                MobileSync backup root (default: ~/Library/Application Support/MobileSync/Backup)
  --backup-id <id>                    Specific backup folder name to scan
  --sample-size <n>                   Diagnostic sample size for relative paths (default: 12)
  --pretty                            Pretty-print JSON output (scan modes)
  --help, -h                          Show help
"""
    print(text)
    exit(0)
}

private func writeTrackPayload(_ tracks: [ScannedTrack], pretty: Bool) throws {
    let payload = ScannerPayload(tracks: tracks)
    let encoder = JSONEncoder()
    if pretty {
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    }
    let data = try encoder.encode(payload)
    FileHandle.standardOutput.write(data)
    FileHandle.standardOutput.write(Data("\n".utf8))
}

private func scanFromBackup(config: Config) throws -> [ScannedTrack] {
    let backupURL = try selectBackupFolder(config: config)
    let manifestURL = backupURL.appendingPathComponent("Manifest.db")

    let fileManager = FileManager.default
    guard fileManager.fileExists(atPath: manifestURL.path) else {
        throw CLIError.backupNotFound("Manifest.db not found in backup: \(backupURL.path)")
    }

    let candidates = try audioCandidatesFromManifest(backupURL: backupURL, manifestURL: manifestURL)
    if candidates.isEmpty {
        fputs("[iOSMusicExtractorScanner] no audio records found in Manifest.db\n", stderr)
        return []
    }

    var results: [ScannedTrack] = []
    results.reserveCapacity(candidates.count)

    for candidate in candidates {
        guard FileManager.default.fileExists(atPath: candidate.resolvedURL.path) else { continue }
        if let scanned = scannedTrack(from: candidate.resolvedURL) {
            results.append(scanned)
        }
    }

    fputs("[iOSMusicExtractorScanner] scanned \(results.count) track(s) from backup\n", stderr)
    return results
}

private func diagnoseBackup(config: Config) throws -> DiagnosticReport {
    let backupURL = try selectBackupFolder(config: config)
    let manifestURL = backupURL.appendingPathComponent("Manifest.db")

    guard FileManager.default.fileExists(atPath: manifestURL.path) else {
        throw CLIError.backupNotFound("Manifest.db not found in backup: \(backupURL.path)")
    }

    let candidates = try audioCandidatesFromManifest(backupURL: backupURL, manifestURL: manifestURL)
    let mediaSamples = try mediaRelatedPathSamplesFromManifest(manifestURL: manifestURL, limit: config.sampleSize)

    var resolvedCount = 0
    var validAudioCount = 0

    for candidate in candidates {
        let path = candidate.resolvedURL.path
        guard FileManager.default.fileExists(atPath: path) else { continue }
        resolvedCount += 1

        if isValidAudioAsset(candidate.resolvedURL) {
            validAudioCount += 1
        }
    }

    return DiagnosticReport(
        backupFolder: backupURL,
        audioCandidateCount: candidates.count,
        mediaRelatedPathSamples: mediaSamples,
        resolvedFileCount: resolvedCount,
        validAudioAssetCount: validAudioCount
    )
}

private func printDiagnosticReport(_ report: DiagnosticReport) {
    fputs("[diagnose] Backup folder: \(report.backupFolder.path)\n", stderr)
    fputs("[diagnose] Audio candidates from Manifest.db: \(report.audioCandidateCount)\n", stderr)
    fputs("[diagnose] Resolved backup files found on disk: \(report.resolvedFileCount)\n", stderr)
    fputs("[diagnose] Resolved files that look like valid audio assets: \(report.validAudioAssetCount)\n", stderr)

    if report.mediaRelatedPathSamples.isEmpty {
        fputs("[diagnose] Media-like relativePath samples: none\n", stderr)
    } else {
        fputs("[diagnose] Media-like relativePath samples:\n", stderr)
        for sample in report.mediaRelatedPathSamples {
            fputs("  - \(sample)\n", stderr)
        }
    }

    fputs("[diagnose] Summary: \(report.summary)\n", stderr)
}

private func selectBackupFolder(config: Config) throws -> URL {
    let fileManager = FileManager.default
    guard fileManager.fileExists(atPath: config.backupRoot.path) else {
        throw CLIError.backupNotFound("Backup root not found: \(config.backupRoot.path)")
    }

    if let backupID = config.backupID {
        let explicit = config.backupRoot.appendingPathComponent(backupID, isDirectory: true)
        guard fileManager.fileExists(atPath: explicit.path) else {
            throw CLIError.backupNotFound("Backup folder not found: \(explicit.path)")
        }
        return explicit
    }

    let folders = (try fileManager.contentsOfDirectory(at: config.backupRoot, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]))
        .filter { $0.hasDirectoryPath }

    guard !folders.isEmpty else {
        throw CLIError.backupNotFound("No backup folders found in \(config.backupRoot.path)")
    }

    let withManifest = folders.filter {
        fileManager.fileExists(atPath: $0.appendingPathComponent("Manifest.db").path)
    }

    let candidates = withManifest.isEmpty ? folders : withManifest

    let sorted = try candidates.sorted { lhs, rhs in
        let lDate = try lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate ?? .distantPast
        let rDate = try rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate ?? .distantPast
        return lDate > rDate
    }

    guard let latest = sorted.first else {
        throw CLIError.backupNotFound("Could not select a backup folder")
    }

    return latest
}

private func audioCandidatesFromManifest(backupURL: URL, manifestURL: URL) throws -> [AudioCandidate] {
    var db: OpaquePointer?
    guard sqlite3_open_v2(manifestURL.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
        defer { sqlite3_close(db) }
        let message = db.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "unknown sqlite error"
        throw CLIError.sqliteError("Failed to open Manifest.db: \(message)")
    }
    defer { sqlite3_close(db) }

    let sql = """
SELECT fileID, relativePath
FROM Files
WHERE lower(relativePath) LIKE '%.mp3'
   OR lower(relativePath) LIKE '%.m4a'
   OR lower(relativePath) LIKE '%.aac'
   OR lower(relativePath) LIKE '%.wav'
   OR lower(relativePath) LIKE '%.aif'
   OR lower(relativePath) LIKE '%.aiff'
   OR lower(relativePath) LIKE '%.alac';
"""

    var statement: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
        let message = String(cString: sqlite3_errmsg(db))
        throw CLIError.sqliteError("Failed to prepare query: \(message)")
    }
    defer { sqlite3_finalize(statement) }

    var candidates: [AudioCandidate] = []

    while sqlite3_step(statement) == SQLITE_ROW {
        guard
            let fileIDC = sqlite3_column_text(statement, 0),
            let relativePathC = sqlite3_column_text(statement, 1)
        else {
            continue
        }

        let fileID = String(cString: fileIDC)
        let relativePath = String(cString: relativePathC)
        guard fileID.count >= 2 else { continue }

        let prefix = String(fileID.prefix(2))
        let resolvedURL = backupURL
            .appendingPathComponent(prefix, isDirectory: true)
            .appendingPathComponent(fileID, isDirectory: false)

        candidates.append(AudioCandidate(fileID: fileID, relativePath: relativePath, resolvedURL: resolvedURL))
    }

    return candidates
}

private func mediaRelatedPathSamplesFromManifest(manifestURL: URL, limit: Int) throws -> [String] {
    var db: OpaquePointer?
    guard sqlite3_open_v2(manifestURL.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
        defer { sqlite3_close(db) }
        let message = db.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "unknown sqlite error"
        throw CLIError.sqliteError("Failed to open Manifest.db for media samples: \(message)")
    }
    defer { sqlite3_close(db) }

    let sql = """
SELECT relativePath
FROM Files
WHERE lower(relativePath) LIKE '%media%'
   OR lower(relativePath) LIKE '%music%'
   OR lower(relativePath) LIKE '%itunes%'
   OR lower(relativePath) LIKE '%.mp3'
   OR lower(relativePath) LIKE '%.m4a'
   OR lower(relativePath) LIKE '%.aac'
ORDER BY relativePath
LIMIT ?;
"""

    var statement: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
        let message = String(cString: sqlite3_errmsg(db))
        throw CLIError.sqliteError("Failed to prepare media sample query: \(message)")
    }
    defer { sqlite3_finalize(statement) }

    sqlite3_bind_int(statement, 1, Int32(limit))

    var samples: [String] = []
    while sqlite3_step(statement) == SQLITE_ROW {
        guard let text = sqlite3_column_text(statement, 0) else { continue }
        samples.append(String(cString: text))
    }
    return samples
}

private func isValidAudioAsset(_ fileURL: URL) -> Bool {
    let ext = fileURL.pathExtension.lowercased()
    guard audioExtensions.contains(ext) else { return false }

    let asset = AVURLAsset(url: fileURL)
    let duration = asset.duration.seconds
    return duration.isFinite && duration > 0
}

private func scannedTrack(from fileURL: URL) -> ScannedTrack? {
    let ext = fileURL.pathExtension.lowercased()
    guard audioExtensions.contains(ext) else { return nil }

    let asset = AVURLAsset(url: fileURL)
    let metadata = asset.commonMetadata

    let artist = metadata.stringValue(for: .commonIdentifierArtist)
    let albumArtist = metadata.stringValue(for: .id3MetadataBand)
    let album = metadata.stringValue(for: .commonIdentifierAlbumName)
    let title = metadata.stringValue(for: .commonIdentifierTitle)
    let genre = metadata.stringValue(for: .id3MetadataContentType)
    let composer = metadata.stringValue(for: .commonIdentifierCreator)
    let comments = metadata.stringValue(for: .id3MetadataComments)
    let year = metadata.intValue(for: .id3MetadataYear)

    let duration = asset.duration.seconds

    return ScannedTrack(
        artist: artist,
        albumArtist: albumArtist,
        album: album,
        title: title,
        trackNumber: nil,
        discNumber: nil,
        genre: genre,
        year: year,
        composer: composer,
        comments: comments,
        duration: duration.isFinite ? duration : nil,
        bitrate: nil,
        fileExtension: ext,
        sourcePath: fileURL.path
    )
}

private extension Array where Element == AVMetadataItem {
    func stringValue(for identifier: AVMetadataIdentifier) -> String? {
        first(where: { $0.identifier == identifier })?.stringValue
    }

    func intValue(for identifier: AVMetadataIdentifier) -> Int? {
        guard let text = first(where: { $0.identifier == identifier })?.stringValue else { return nil }
        return Int(text)
    }
}
