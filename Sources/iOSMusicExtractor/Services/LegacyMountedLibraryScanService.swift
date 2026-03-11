import AVFoundation
import Foundation

final class LegacyMountedLibraryScanService: LibraryScanService {
    func scan(device: ConnectedDevice?) async throws -> [TrackMetadata] {
        let fileManager = FileManager.default
        guard let volumeURLs = fileManager.mountedVolumeURLs(includingResourceValuesForKeys: nil) else {
            return []
        }

        let candidates = volumeURLs.map { $0.appendingPathComponent("iPod_Control/Music") }
        let reachable = candidates.filter { fileManager.fileExists(atPath: $0.path) }

        guard !reachable.isEmpty else {
            throw ScanError.unsupported("No mounted iPod_Control/Music path found. Direct-device scan path did not return tracks; check Diagnostic Output for device trust/readability details.")
        }

        var tracks: [TrackMetadata] = []
        for root in reachable {
            let enumerator = fileManager.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles])
            while let fileURL = enumerator?.nextObject() as? URL {
                guard ["mp3", "m4a", "aac", "wav", "aiff", "alac"].contains(fileURL.pathExtension.lowercased()) else { continue }
                if let track = await metadataTrack(for: fileURL) {
                    tracks.append(track)
                }
            }
        }
        return tracks
    }

    private func metadataTrack(for fileURL: URL) async -> TrackMetadata? {
        let asset = AVURLAsset(url: fileURL)
        do {
            let durationSeconds = try await asset.load(.duration).seconds
            let metadata = try await asset.load(.commonMetadata)
            let artist = metadata.stringValue(for: .commonIdentifierArtist)
            let album = metadata.stringValue(for: .commonIdentifierAlbumName)
            let title = metadata.stringValue(for: .commonIdentifierTitle)
            let genre = metadata.stringValue(for: .id3MetadataContentType)
            let composer = metadata.stringValue(for: .commonIdentifierCreator)

            return TrackMetadata(
                artist: artist,
                albumArtist: artist,
                album: album,
                title: title,
                trackNumber: nil,
                discNumber: nil,
                genre: genre,
                year: nil,
                composer: composer,
                comments: nil,
                duration: durationSeconds.isFinite ? durationSeconds : nil,
                bitrate: nil,
                fileExtension: fileURL.pathExtension,
                sourceURL: fileURL,
                artworkData: nil
            )
        } catch {
            return nil
        }
    }
}

private extension Array where Element == AVMetadataItem {
    func stringValue(for identifier: AVMetadataIdentifier) -> String? {
        first(where: { $0.identifier == identifier })?.stringValue
    }
}
