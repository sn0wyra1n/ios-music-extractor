import Foundation

final class TrackExportService: ExportService {
    private let logging: LoggingService
    private let metadataWriter: MetadataTagWriter

    init(logging: LoggingService, metadataWriter: MetadataTagWriter = BasicMetadataTagWriter()) {
        self.logging = logging
        self.metadataWriter = metadataWriter
    }

    func export(
        tracks: [TrackMetadata],
        destinationRoot: URL,
        duplicateStrategy: ExportDuplicateStrategy,
        onProgress: @escaping @Sendable (ExportProgress) -> Void
    ) async throws -> ExportResult {
        guard !tracks.isEmpty else { throw ExportError.emptySelection }

        let fileManager = FileManager.default
        let exportBase = destinationRoot.appendingPathComponent("Music", isDirectory: true)

        do {
            try fileManager.createDirectory(at: exportBase, withIntermediateDirectories: true)
        } catch {
            throw ExportError.cannotCreateDestination(exportBase)
        }

        var progress = ExportProgress(total: tracks.count)
        logging.log(.info, "Export started for \(tracks.count) track(s) to \(exportBase.path)")
        for track in tracks where track.hasFallbackOnlyMetadata {
            logging.log(.warning, "export received fallback-only metadata: sourceURL=\(track.sourceURL.path) artist=\(track.artist) album=\(track.album) title=\(track.title) trackNumber=\(track.trackNumber.map(String.init) ?? "nil")")
        }
        onProgress(progress)

        for track in tracks {
            progress.currentTrackTitle = track.title

            do {
                let destinationURL = try prepareDestinationURL(
                    for: track,
                    exportBase: exportBase,
                    duplicateStrategy: duplicateStrategy,
                    fileManager: fileManager
                )

                if duplicateStrategy == .skip && fileManager.fileExists(atPath: destinationURL.path) {
                    progress.skipped += 1
                    logging.log(.warning, "Skipped duplicate: \(destinationURL.lastPathComponent)")
                } else {
                    try copyTrack(track, to: destinationURL, duplicateStrategy: duplicateStrategy, fileManager: fileManager)
                    try metadataWriter.applyMetadata(from: track, to: destinationURL)
                    progress.succeeded += 1
                }
            } catch {
                progress.failed += 1
                logging.log(.error, "Failed exporting '\(track.title)': \(error.localizedDescription)")
            }

            progress.processed += 1
            onProgress(progress)
        }

        logging.log(.info, "Export finished: success=\(progress.succeeded), skipped=\(progress.skipped), failed=\(progress.failed)")
        let logFile = try logging.writeExportLogFileIfNeeded(in: destinationRoot)

        return ExportResult(progress: progress, outputRoot: exportBase, logFile: logFile)
    }

    private func copyTrack(
        _ track: TrackMetadata,
        to destinationURL: URL,
        duplicateStrategy: ExportDuplicateStrategy,
        fileManager: FileManager
    ) throws {
        if duplicateStrategy == .overwrite, fileManager.fileExists(atPath: destinationURL.path) {
            try fileManager.removeItem(at: destinationURL)
        }
        try fileManager.copyItem(at: track.sourceURL, to: destinationURL)
    }

    private func prepareDestinationURL(
        for track: TrackMetadata,
        exportBase: URL,
        duplicateStrategy: ExportDuplicateStrategy,
        fileManager: FileManager
    ) throws -> URL {
        let artist = PathSanitizer.sanitize(track.normalizedArtist)
        let album = PathSanitizer.sanitize(track.normalizedAlbum)

        let folder = exportBase
            .appendingPathComponent(artist, isDirectory: true)
            .appendingPathComponent(album, isDirectory: true)

        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)

        let stem = filenameStem(for: track)
        let ext = track.fileExtension.isEmpty ? "bin" : track.fileExtension
        var candidate = folder.appendingPathComponent("\(stem).\(ext)")

        guard fileManager.fileExists(atPath: candidate.path) else {
            return candidate
        }

        switch duplicateStrategy {
        case .overwrite, .skip:
            return candidate
        case .rename:
            var index = 1
            while fileManager.fileExists(atPath: candidate.path) {
                candidate = folder.appendingPathComponent("\(stem) (\(index)).\(ext)")
                index += 1
            }
            logging.log(.warning, "Duplicate renamed: \(candidate.lastPathComponent)")
            return candidate
        }
    }

    private func filenameStem(for track: TrackMetadata) -> String {
        let title = PathSanitizer.sanitize(track.normalizedTitle)
        guard let trackNumber = track.trackNumber else {
            return title
        }

        let paddedTrack = String(format: "%02d", trackNumber)
        if let discNumber = track.discNumber, discNumber > 1 {
            return "\(discNumber)-\(paddedTrack) - \(title)"
        }
        return "\(paddedTrack) - \(title)"
    }
}
