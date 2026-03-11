import Foundation

final class ExternalCommandLibraryScanService: LibraryScanService {
    private let envVarName = "IPOD_SCANNER_COMMAND"

    func scan(device: ConnectedDevice?) async throws -> [TrackMetadata] {
        guard let command = ProcessInfo.processInfo.environment[envVarName], !command.isEmpty else {
            throw ScanError.adapterUnavailable
        }

        let output = try run(command: command, device: device)
        return try decodeTracks(from: output)
    }

    private func run(command: String, device: ConnectedDevice?) throws -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        var fullCommand = command
        if let device {
            fullCommand += " --device-id \"\(device.id)\""
        }
        process.arguments = ["-lc", fullCommand]

        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr

        try process.run()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            let errorText = String(data: stderr.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? "unknown error"
            throw ScanError.unreadableDevice("scanner command failed: \(errorText)")
        }

        return stdout.fileHandleForReading.readDataToEndOfFile()
    }

    private func decodeTracks(from data: Data) throws -> [TrackMetadata] {
        let payload = try JSONDecoder().decode(ScannerPayload.self, from: data)
        return payload.tracks.map { item in
            TrackMetadata(
                artist: item.artist,
                albumArtist: item.albumArtist,
                album: item.album,
                title: item.title,
                trackNumber: item.trackNumber,
                discNumber: item.discNumber,
                genre: item.genre,
                year: item.year,
                composer: item.composer,
                comments: item.comments,
                duration: item.duration,
                bitrate: item.bitrate,
                fileExtension: item.fileExtension,
                sourceURL: URL(fileURLWithPath: item.sourcePath),
                artworkData: nil
            )
        }
    }
}

private struct ScannerPayload: Decodable {
    var tracks: [ScannedTrack]
}

private struct ScannedTrack: Decodable {
    var artist: String?
    var albumArtist: String?
    var album: String?
    var title: String?
    var trackNumber: Int?
    var discNumber: Int?
    var genre: String?
    var year: Int?
    var composer: String?
    var comments: String?
    var duration: Double?
    var bitrate: Int?
    var fileExtension: String
    var sourcePath: String
}
