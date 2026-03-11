import Foundation

// Boundary: writing tags in-place across all formats is complex and format-specific.
// This implementation keeps original embedded tags by file copy and does no destructive rewrite.
final class BasicMetadataTagWriter: MetadataTagWriter {
    func applyMetadata(from track: TrackMetadata, to outputURL: URL) throws {
        _ = track
        _ = outputURL
    }
}
