import AVFoundation
import Foundation

final class DirectDeviceLibraryService: LibraryScanService, LibraryDiagnosticService, LibraryScanProgressReporting {
    var onImportProgress: ((ImportProgress) -> Void)?
    private let audioExtensions = Set(["mp3", "m4a", "aac", "wav", "aif", "aiff", "alac"])

    // Practical macOS direct-device path via local bridge tools.
    // This path uses libimobiledevice-compatible binaries when available:
    // idevice_id, idevicepair, ideviceinfo, ifuse.
    // If bridge tools are missing or access is blocked, we return explicit diagnostics (no fake success).

    func scan(device: ConnectedDevice?) async throws -> [TrackMetadata] {
        let tools = BridgeToolsStatus.detect()
        let connected = try detectConnectedDevice(preferred: device)

        guard let connected else {
            throw ScanError.unsupported("No connected iOS device detected for direct scan.")
        }

        let trusted = tools.hasPairingTools ? validateTrust(udid: connected.udid) : false
        guard trusted else {
            throw ScanError.unsupported("Connected device is not trusted. Unlock the iOS device and tap Trust on the device.")
        }

        guard tools.hasMountTools else {
            throw ScanError.unsupported("Direct device channel is not readable. Ensure bridge tools are installed and pairing is valid.")
        }

        let mountPoint = makeMountPoint()
        defer { cleanupMountPoint(mountPoint) }

        guard mountDevice(udid: connected.udid, mountPoint: mountPoint) else {
            throw ScanError.unsupported("Device was detected but could not be mounted via ifuse. Device may be locked, not trusted, or bridge access is restricted.")
        }
        defer { _ = unmountDevice(mountPoint) }

        guard let mediaRoot = locateMediaLibraryRoot(in: mountPoint) else {
            throw ScanError.unsupported("Media library is not accessible through current direct-device bridge.")
        }

        let enumeration = inspectFilesystemEnumeration(at: mediaRoot)
        logEnumerationDiagnostics(context: "scan", mediaRoot: mediaRoot, diagnostics: enumeration)

        return try await captureTracks(fromMediaRoot: mediaRoot)
    }

    func diagnose(device: ConnectedDevice?) async throws -> LibraryDiagnosticReport {
        let tools = BridgeToolsStatus.detect()
        let connected = try detectConnectedDevice(preferred: device)

        guard let connected else {
            return LibraryDiagnosticReport(
                generatedAt: Date(),
                deviceName: device?.name ?? "iOS device",
                deviceIdentifier: device?.id,
                deviceDetected: false,
                deviceTrusted: false,
                deviceReadable: false,
                mediaLibraryAccessible: false,
                availableBridgeTools: tools.available,
                missingBridgeTools: tools.missing,
                selectedSourcePath: nil,
                audioCandidateCount: 0,
                mediaRelatedPathSamples: [],
                resolvedAudioFileCount: 0,
                validAudioFileCount: 0,
                mediaRootExists: nil,
                mediaRootIsDirectory: nil,
                mediaRootImmediateChildCount: nil,
                mediaRootImmediateChildNames: [],
                mediaRootRecursiveItemCount: nil,
                mediaRootRecursiveSamplePaths: [],
                mediaRootRecursiveComposition: nil,
                mediaRootHasFxxFoldersWithoutFiles: nil,
                mediaRootExtensionCounts: [],
                summary: "No connected iOS device was detected for direct-device scanning."
            )
        }

        let trusted = tools.hasPairingTools ? validateTrust(udid: connected.udid) : false

        guard tools.hasMountTools else {
            return LibraryDiagnosticReport(
                generatedAt: Date(),
                deviceName: connected.name,
                deviceIdentifier: connected.udid,
                deviceDetected: true,
                deviceTrusted: trusted,
                deviceReadable: false,
                mediaLibraryAccessible: false,
                availableBridgeTools: tools.available,
                missingBridgeTools: tools.missing,
                selectedSourcePath: nil,
                audioCandidateCount: 0,
                mediaRelatedPathSamples: [],
                resolvedAudioFileCount: 0,
                validAudioFileCount: 0,
                mediaRootExists: nil,
                mediaRootIsDirectory: nil,
                mediaRootImmediateChildCount: nil,
                mediaRootImmediateChildNames: [],
                mediaRootRecursiveItemCount: nil,
                mediaRootRecursiveSamplePaths: [],
                mediaRootRecursiveComposition: nil,
                mediaRootHasFxxFoldersWithoutFiles: nil,
                mediaRootExtensionCounts: [],
                summary: "Direct-device bridge tools are missing. Install libimobiledevice + ifuse to enable direct iOS media access."
            )
        }

        let mountPoint = makeMountPoint()
        defer { cleanupMountPoint(mountPoint) }

        let mounted = mountDevice(udid: connected.udid, mountPoint: mountPoint)
        guard mounted else {
            return LibraryDiagnosticReport(
                generatedAt: Date(),
                deviceName: connected.name,
                deviceIdentifier: connected.udid,
                deviceDetected: true,
                deviceTrusted: trusted,
                deviceReadable: false,
                mediaLibraryAccessible: false,
                availableBridgeTools: tools.available,
                missingBridgeTools: tools.missing,
                selectedSourcePath: nil,
                audioCandidateCount: 0,
                mediaRelatedPathSamples: [],
                resolvedAudioFileCount: 0,
                validAudioFileCount: 0,
                mediaRootExists: nil,
                mediaRootIsDirectory: nil,
                mediaRootImmediateChildCount: nil,
                mediaRootImmediateChildNames: [],
                mediaRootRecursiveItemCount: nil,
                mediaRootRecursiveSamplePaths: [],
                mediaRootRecursiveComposition: nil,
                mediaRootHasFxxFoldersWithoutFiles: nil,
                mediaRootExtensionCounts: [],
                summary: "Device was detected but could not be mounted via ifuse. Device may be locked, not trusted, or bridge access is restricted."
            )
        }

        defer { _ = unmountDevice(mountPoint) }

        guard let mediaRoot = locateMediaLibraryRoot(in: mountPoint) else {
            return LibraryDiagnosticReport(
                generatedAt: Date(),
                deviceName: connected.name,
                deviceIdentifier: connected.udid,
                deviceDetected: true,
                deviceTrusted: trusted,
                deviceReadable: true,
                mediaLibraryAccessible: false,
                availableBridgeTools: tools.available,
                missingBridgeTools: tools.missing,
                selectedSourcePath: mountPoint.path,
                audioCandidateCount: 0,
                mediaRelatedPathSamples: sampleMediaLikePaths(from: mountPoint),
                resolvedAudioFileCount: 0,
                validAudioFileCount: 0,
                mediaRootExists: nil,
                mediaRootIsDirectory: nil,
                mediaRootImmediateChildCount: nil,
                mediaRootImmediateChildNames: [],
                mediaRootRecursiveItemCount: nil,
                mediaRootRecursiveSamplePaths: [],
                mediaRootRecursiveComposition: nil,
                mediaRootHasFxxFoldersWithoutFiles: nil,
                mediaRootExtensionCounts: [],
                summary: "Device mount is readable, but media library folders were not found in accessible AFC domain."
            )
        }

        let enumeration = inspectFilesystemEnumeration(at: mediaRoot)
        logEnumerationDiagnostics(context: "diagnose", mediaRoot: mediaRoot, diagnostics: enumeration)

        let audioCandidateCount = audioCandidateCount(from: enumeration.extensionCounts)
        let summary: String
        if audioCandidateCount > 0 {
            summary = "Direct device access succeeded and media files were enumerated by extension. You can scan and export tracks directly."
        } else {
            summary = "Media root is accessible but no audio candidates were discovered."
        }

        return LibraryDiagnosticReport(
            generatedAt: Date(),
            deviceName: connected.name,
            deviceIdentifier: connected.udid,
            deviceDetected: true,
            deviceTrusted: trusted,
            deviceReadable: true,
            mediaLibraryAccessible: true,
            availableBridgeTools: tools.available,
            missingBridgeTools: tools.missing,
            selectedSourcePath: mediaRoot.path,
            audioCandidateCount: audioCandidateCount,
            mediaRelatedPathSamples: enumeration.recursiveSamplePaths,
            resolvedAudioFileCount: audioCandidateCount,
            validAudioFileCount: audioCandidateCount,
            mediaRootExists: enumeration.exists,
            mediaRootIsDirectory: enumeration.isDirectory,
            mediaRootImmediateChildCount: enumeration.immediateChildCount,
            mediaRootImmediateChildNames: enumeration.immediateChildNames,
            mediaRootRecursiveItemCount: enumeration.recursiveItemCount,
            mediaRootRecursiveSamplePaths: enumeration.recursiveSamplePaths,
            mediaRootRecursiveComposition: enumeration.recursiveComposition,
            mediaRootHasFxxFoldersWithoutFiles: enumeration.hasFxxFoldersWithoutFiles,
            mediaRootExtensionCounts: enumeration.extensionCounts.sorted { lhs, rhs in
                if lhs.value == rhs.value {
                    return lhs.key < rhs.key
                }
                return lhs.value > rhs.value
            }.map { (extensionName: $0.key, count: $0.value) },
            summary: summary
        )
    }

    private func captureTracks(fromMediaRoot mediaRoot: URL) async throws -> [TrackMetadata] {
        let fileManager = FileManager.default
        let captureDirectory = try makeCaptureDirectory()
        let manifestURL = captureDirectory.appendingPathComponent("capture-manifest.json")
        let audioFiles = collectAudioFiles(fromMediaRoot: mediaRoot)

        var manifestEntries: [CapturedFileManifestEntry] = []
        var tracks: [TrackMetadata] = []

        try writeCaptureManifest(entries: manifestEntries, to: manifestURL)
        debug("[scan] capture directory: \(captureDirectory.path)")
        debug("[scan] audio files queued for capture: \(audioFiles.count)")
        onImportProgress?(ImportProgress(total: audioFiles.count, processed: 0, currentFileName: nil))

        for (index, fileURL) in audioFiles.enumerated() {
            let ext = fileURL.pathExtension.lowercased()
            let progressLabel = "\(index + 1)/\(audioFiles.count)"
            let destinationURL = captureDestinationURL(originalURL: fileURL, mediaRoot: mediaRoot, captureDirectory: captureDirectory)

            debug("[scan] copy start [\(progressLabel)] source=\(fileURL.path)")
            debug("[scan] copy start [\(progressLabel)] destination=\(destinationURL.path)")

            do {
                onImportProgress?(ImportProgress(total: audioFiles.count, processed: index, currentFileName: fileURL.lastPathComponent))
                let capturedURL = try await copyToCaptureDirectoryWithTimeout(
                    originalURL: fileURL,
                    mediaRoot: mediaRoot,
                    captureDirectory: captureDirectory,
                    fileManager: fileManager,
                    timeoutNanoseconds: 30 * 1_000_000_000
                )
                let attributes = try fileManager.attributesOfItem(atPath: capturedURL.path)
                let fileSize = (attributes[.size] as? NSNumber)?.int64Value ?? 0

                manifestEntries.append(
                    CapturedFileManifestEntry(
                        originalDevicePath: fileURL.path,
                        localCopiedPath: capturedURL.path,
                        fileExtension: ext,
                        fileSize: fileSize,
                        timestamp: Date()
                    )
                )
                try writeCaptureManifest(entries: manifestEntries, to: manifestURL)
                tracks.append(metadataTrack(fromCapturedFile: capturedURL))
                onImportProgress?(ImportProgress(total: audioFiles.count, processed: index + 1, currentFileName: capturedURL.lastPathComponent))
                debug("[scan] copy success [\(progressLabel)] size=\(fileSize)")
            } catch {
                onImportProgress?(ImportProgress(total: audioFiles.count, processed: index + 1, currentFileName: fileURL.lastPathComponent))
                debug("[scan] copy failure [\(progressLabel)] error=\(error.localizedDescription)")
            }
        }

        onImportProgress?(ImportProgress(total: audioFiles.count, processed: audioFiles.count, currentFileName: nil))
        debug("[scan] captured files: \(tracks.count)")
        return tracks
    }

    private func trackFallback(from fileURL: URL) -> TrackMetadata {
        let titleFromFileName = fileURL.deletingPathExtension().lastPathComponent

        return TrackMetadata(
            artist: nil,
            albumArtist: nil,
            album: nil,
            title: titleFromFileName.isEmpty ? nil : titleFromFileName,
            trackNumber: nil,
            discNumber: nil,
            genre: nil,
            year: nil,
            composer: nil,
            comments: nil,
            duration: nil,
            bitrate: nil,
            fileExtension: fileURL.pathExtension,
            sourceURL: fileURL,
            artworkData: nil
        )
    }

    private func metadataTrack(fromCapturedFile fileURL: URL) -> TrackMetadata {
        let ext = fileURL.pathExtension.lowercased()

        if ext == "mp3" {
            let result = parseID3Metadata(from: fileURL)
            switch result.status {
            case .parsed(let parsed):
                let track = TrackMetadata(
                    artist: parsed.artist,
                    albumArtist: parsed.albumArtist,
                    album: parsed.album,
                    title: parsed.title,
                    trackNumber: parsed.trackNumber,
                    discNumber: parsed.discNumber,
                    genre: parsed.genre,
                    year: nil,
                    composer: parsed.composer,
                    comments: nil,
                    duration: nil,
                    bitrate: nil,
                    fileExtension: fileURL.pathExtension,
                    sourceURL: fileURL,
                    artworkData: nil
                )
                if track.hasFallbackOnlyMetadata {
                    logMetadataEvent(
                        event: "metadata fallback triggered",
                        sourceURL: fileURL,
                        parserUsed: result.parserUsed,
                        parsedArtist: parsed.artist,
                        parsedAlbum: parsed.album,
                        parsedTitle: parsed.title,
                        parsedTrackNumber: parsed.trackNumber,
                        fallbackTriggered: true,
                        reason: "fallback applied after parse"
                    )
                }
                return track
            case .failed(let reason):
                logMetadataEvent(
                    event: reason == "ID3 parse failed" ? "ID3 parse failed" : "metadata fallback triggered",
                    sourceURL: fileURL,
                    parserUsed: result.parserUsed,
                    parsedArtist: nil,
                    parsedAlbum: nil,
                    parsedTitle: nil,
                    parsedTrackNumber: nil,
                    fallbackTriggered: true,
                    reason: reason
                )
                return trackFallback(from: fileURL)
            }
        }

        let asset = AVURLAsset(url: fileURL)
        let commonMetadata = asset.commonMetadata
        let formatMetadata = asset.availableMetadataFormats.flatMap { asset.metadata(forFormat: $0) }
        let allMetadata = commonMetadata + formatMetadata

        let artist = allMetadata.stringValue(forFirstOf: [
            .commonIdentifierArtist,
            .id3MetadataBand
        ])
        let albumArtist = allMetadata.stringValue(forFirstOf: [
            .id3MetadataBand
        ])
        let album = allMetadata.stringValue(forFirstOf: [
            .commonIdentifierAlbumName
        ])
        let title = allMetadata.stringValue(forFirstOf: [
            .commonIdentifierTitle
        ])
        let genre = normalizeGenreValue(allMetadata.stringValue(forFirstOf: [
            .id3MetadataContentType,
            .iTunesMetadataUserGenre
        ]))
        let composer = allMetadata.stringValue(forFirstOf: [
            .commonIdentifierCreator
        ])
        let trackNumber = allMetadata.intValue(forFirstOf: [
            .id3MetadataTrackNumber
        ])
        let discNumber = allMetadata.intValue(forFirstOf: [
            .id3MetadataPartOfASet
        ])

        let track = TrackMetadata(
            artist: artist,
            albumArtist: albumArtist,
            album: album,
            title: title,
            trackNumber: trackNumber,
            discNumber: discNumber,
            genre: genre,
            year: nil,
            composer: composer,
            comments: nil,
            duration: nil,
            bitrate: nil,
            fileExtension: fileURL.pathExtension,
            sourceURL: fileURL,
            artworkData: nil
        )

        if track.hasFallbackOnlyMetadata {
            let reason = [artist, album, title].allSatisfy({ value in
                guard let value else { return true }
                return value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }) && trackNumber == nil && discNumber == nil ? "metadata fields empty" : "fallback applied after parse"
            logMetadataEvent(
                event: "metadata fallback triggered",
                sourceURL: fileURL,
                parserUsed: "AVFoundation",
                parsedArtist: artist,
                parsedAlbum: album,
                parsedTitle: title,
                parsedTrackNumber: trackNumber,
                fallbackTriggered: true,
                reason: reason
            )
        }

        return track
    }

    private func parseID3Metadata(from fileURL: URL) -> ID3ParseResult {
        guard let data = try? Data(contentsOf: fileURL, options: [.mappedIfSafe]), data.count > 10 else {
            return ID3ParseResult(parserUsed: "ID3", status: .failed("ID3 parse failed"))
        }
        guard String(data: data.prefix(3), encoding: .isoLatin1) == "ID3" else {
            if let parsedV1 = parseID3v1Metadata(from: data) {
                return ID3ParseResult(parserUsed: "ID3v1", status: .parsed(parsedV1))
            }
            return ID3ParseResult(parserUsed: "ID3", status: .failed("ID3 parse failed"))
        }

        let version = Int(data[3])
        let flags = data[5]
        let tagSize = syncSafeInteger(from: data[6...9])
        guard tagSize > 0, data.count >= 10 + tagSize else {
            if let parsedV1 = parseID3v1Metadata(from: data) {
                return ID3ParseResult(parserUsed: "ID3v1", status: .parsed(parsedV1))
            }
            return ID3ParseResult(parserUsed: "ID3", status: .failed("ID3 parse failed"))
        }

        var cursor = 10
        if flags & 0x40 != 0 {
            if version == 4, data.count >= cursor + 4 {
                let extSize = syncSafeInteger(from: data[cursor...(cursor + 3)])
                cursor += extSize + 4
            } else if data.count >= cursor + 4 {
                let extSize = bigEndianInteger(from: data[cursor...(cursor + 3)])
                cursor += extSize + 4
            }
        }

        let tagEnd = min(10 + tagSize, data.count)
        var parsed = ParsedLocalMetadata()
        var unsupportedFrameEncodingSeen = false

        while true {
            let frameHeaderLength = version == 2 ? 6 : 10
            guard cursor + frameHeaderLength <= tagEnd else { break }

            let frameIDLength = version == 2 ? 3 : 4
            let frameIDData = data[cursor..<(cursor + frameIDLength)]
            guard frameIDData.contains(where: { $0 != 0 }),
                  let frameID = String(data: frameIDData, encoding: .isoLatin1) else {
                break
            }

            let frameSize: Int
            if version == 2 {
                frameSize = bigEndianInteger(from: data[(cursor + 3)...(cursor + 5)])
            } else {
                let sizeRange = (cursor + 4)...(cursor + 7)
                frameSize = version == 4 ? syncSafeInteger(from: data[sizeRange]) : bigEndianInteger(from: data[sizeRange])
            }
            if frameSize <= 0 {
                break
            }

            let frameStart = cursor + frameHeaderLength
            let frameEnd = frameStart + frameSize
            guard frameEnd <= tagEnd else { break }

            let frameData = data[frameStart..<frameEnd]
            let decoded = decodeID3TextFrame(frameData)
            if decoded.unsupportedEncoding {
                unsupportedFrameEncodingSeen = true
            }
            if let text = decoded.text {
                applyID3TextFrame(frameID: frameID, value: text, metadata: &parsed)
            }

            cursor = frameEnd
        }

        if parsed.isEmpty {
            if let parsedV1 = parseID3v1Metadata(from: data) {
                return ID3ParseResult(parserUsed: "ID3v1", status: .parsed(parsedV1))
            }
            let reason = unsupportedFrameEncodingSeen ? "unsupported frame/encoding" : "metadata fields empty"
            return ID3ParseResult(parserUsed: "ID3", status: .failed(reason))
        }

        return ID3ParseResult(parserUsed: "ID3", status: .parsed(parsed))
    }

    private func parseID3v1Metadata(from data: Data) -> ParsedLocalMetadata? {
        guard data.count >= 128 else { return nil }
        let tag = data.suffix(128)
        guard String(data: tag.prefix(3), encoding: .isoLatin1) == "TAG" else { return nil }

        var parsed = ParsedLocalMetadata()
        parsed.title = decodeID3v1Field(tag[3..<33])
        parsed.artist = decodeID3v1Field(tag[33..<63])
        parsed.album = decodeID3v1Field(tag[63..<93])

        let commentRange = tag[97..<127]
        if commentRange.count == 30 {
            let commentBytes = Array(commentRange)
            if commentBytes[28] == 0, commentBytes[29] != 0 {
                parsed.trackNumber = Int(commentBytes[29])
            }
        }

        let genreByte = tag[tag.index(tag.startIndex, offsetBy: 127)]
        if let genre = id3v1GenreName(for: genreByte) {
            parsed.genre = genre
        }

        return parsed.isEmpty ? nil : parsed
    }

    private func decodeID3v1Field(_ bytes: Data.SubSequence) -> String? {
        let string = String(data: Data(bytes), encoding: .isoLatin1)?.trimmingCharacters(in: CharacterSet.controlCharacters.union(.whitespacesAndNewlines))
        guard let string, !string.isEmpty else { return nil }
        return string
    }

    private func id3v1GenreName(for byte: UInt8) -> String? {
        let genres = [
            "Blues", "Classic Rock", "Country", "Dance", "Disco", "Funk", "Grunge", "Hip-Hop", "Jazz", "Metal",
            "New Age", "Oldies", "Other", "Pop", "R&B", "Rap", "Reggae", "Rock", "Techno", "Industrial",
            "Alternative", "Ska", "Death Metal", "Pranks", "Soundtrack", "Euro-Techno", "Ambient", "Trip-Hop", "Vocal", "Jazz+Funk",
            "Fusion", "Trance", "Classical", "Instrumental", "Acid", "House", "Game", "Sound Clip", "Gospel", "Noise",
            "AlternRock", "Bass", "Soul", "Punk", "Space", "Meditative", "Instrumental Pop", "Instrumental Rock", "Ethnic", "Gothic",
            "Darkwave", "Techno-Industrial", "Electronic", "Pop-Folk", "Eurodance", "Dream", "Southern Rock", "Comedy", "Cult", "Gangsta",
            "Top 40", "Christian Rap", "Pop/Funk", "Jungle", "Native US", "Cabaret", "New Wave", "Psychadelic", "Rave", "Showtunes",
            "Trailer", "Lo-Fi", "Tribal", "Acid Punk", "Acid Jazz", "Polka", "Retro", "Musical", "Rock & Roll", "Hard Rock"
        ]
        let index = Int(byte)
        guard genres.indices.contains(index) else { return nil }
        return genres[index]
    }

    private func logMetadataEvent(
        event: String,
        sourceURL: URL,
        parserUsed: String,
        parsedArtist: String?,
        parsedAlbum: String?,
        parsedTitle: String?,
        parsedTrackNumber: Int?,
        fallbackTriggered: Bool,
        reason: String
    ) {
        debug("[metadata] \(event): sourceURL=\(sourceURL.path) parserUsed=\(parserUsed) parsedArtist=\(parsedArtist ?? "nil") parsedAlbum=\(parsedAlbum ?? "nil") parsedTitle=\(parsedTitle ?? "nil") parsedTrackNumber=\(parsedTrackNumber.map(String.init) ?? "nil") fallbackTriggered=\(fallbackTriggered) reason=\(reason)")
    }

    private func applyID3TextFrame(frameID: String, value: String, metadata: inout ParsedLocalMetadata) {
        switch frameID {
        case "TPE1", "TP1":
            metadata.artist = value
        case "TPE2", "TP2":
            metadata.albumArtist = value
        case "TALB", "TAL":
            metadata.album = value
        case "TIT2", "TT2":
            metadata.title = value
        case "TRCK", "TRK":
            metadata.trackNumber = parseNumericTagValue(value)
        case "TPOS", "TPA":
            metadata.discNumber = parseNumericTagValue(value)
        case "TCON", "TCO":
            metadata.genre = normalizeGenreValue(value)
        case "TCOM", "TCM":
            metadata.composer = value
        default:
            break
        }
    }

    private func decodeID3TextFrame(_ frameData: Data) -> DecodedID3TextFrame {
        guard let encodingByte = frameData.first else {
            return DecodedID3TextFrame(text: nil, unsupportedEncoding: false)
        }
        let payload = frameData.dropFirst()
        let text: String?
        let unsupportedEncoding: Bool

        switch encodingByte {
        case 0:
            text = String(data: payload, encoding: .isoLatin1)
            unsupportedEncoding = false
        case 1:
            text = String(data: payload, encoding: .utf16)
            unsupportedEncoding = false
        case 2:
            text = String(data: payload, encoding: .utf16BigEndian)
            unsupportedEncoding = false
        case 3:
            text = String(data: payload, encoding: .utf8)
            unsupportedEncoding = false
        default:
            text = nil
            unsupportedEncoding = true
        }

        return DecodedID3TextFrame(
            text: text?.trimmingCharacters(in: .whitespacesAndNewlines),
            unsupportedEncoding: unsupportedEncoding
        )
    }

    private func normalizeGenreValue(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if trimmed.first == "(", trimmed.last == ")" {
            let inner = String(trimmed.dropFirst().dropLast())
            if inner.allSatisfy({ $0.isNumber }), let index = Int(inner), UInt8(exactly: index).flatMap(id3v1GenreName(for:)) != nil {
                return UInt8(exactly: index).flatMap(id3v1GenreName(for:))
            }
        }

        if trimmed.allSatisfy({ $0.isNumber }), let index = Int(trimmed), UInt8(exactly: index).flatMap(id3v1GenreName(for:)) != nil {
            return UInt8(exactly: index).flatMap(id3v1GenreName(for:))
        }

        return trimmed
    }

    private func parseNumericTagValue(_ value: String) -> Int? {
        let firstComponent = value.split(separator: "/").first.map(String.init) ?? value
        return Int(firstComponent.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private func syncSafeInteger(from bytes: Data.SubSequence) -> Int {
        bytes.reduce(0) { partial, byte in
            (partial << 7) | Int(byte & 0x7F)
        }
    }

    private func bigEndianInteger(from bytes: Data.SubSequence) -> Int {
        bytes.reduce(0) { partial, byte in
            (partial << 8) | Int(byte)
        }
    }

    private func makeCaptureDirectory() throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("iOSMusicExtractor-Captures", isDirectory: true)
        let sessionDirectory = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: sessionDirectory, withIntermediateDirectories: true)
        return sessionDirectory
    }

    private func collectAudioFiles(fromMediaRoot mediaRoot: URL) -> [URL] {
        let fileManager = FileManager.default
        let enumerator = fileManager.enumerator(at: mediaRoot, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles])
        var audioFiles: [URL] = []

        while let fileURL = enumerator?.nextObject() as? URL {
            let ext = fileURL.pathExtension.lowercased()
            guard audioExtensions.contains(ext) else { continue }
            audioFiles.append(fileURL)
        }

        return audioFiles
    }

    private func captureDestinationURL(originalURL: URL, mediaRoot: URL, captureDirectory: URL) -> URL {
        let relativePath = relativePathForCapture(originalURL: originalURL, mediaRoot: mediaRoot)
        return captureDirectory.appendingPathComponent(relativePath, isDirectory: false)
    }

    private func copyToCaptureDirectoryWithTimeout(
        originalURL: URL,
        mediaRoot: URL,
        captureDirectory: URL,
        fileManager: FileManager,
        timeoutNanoseconds: UInt64
    ) async throws -> URL {
        let destinationURL = captureDestinationURL(originalURL: originalURL, mediaRoot: mediaRoot, captureDirectory: captureDirectory)

        return try await withThrowingTaskGroup(of: URL.self) { group in
            group.addTask {
                try self.streamCopyToCaptureDirectory(
                    originalURL: originalURL,
                    destinationURL: destinationURL,
                    fileManager: fileManager
                )
                return destinationURL
            }
            group.addTask {
                try await Task.sleep(nanoseconds: timeoutNanoseconds)
                throw ScanError.unreadableDevice("Timed out copying file from mounted device: \(originalURL.lastPathComponent)")
            }

            let result = try await group.next()!
            group.cancelAll()
            return result
        }
    }

    private func streamCopyToCaptureDirectory(
        originalURL: URL,
        destinationURL: URL,
        fileManager: FileManager
    ) throws {
        let parentDirectory = destinationURL.deletingLastPathComponent()
        try fileManager.createDirectory(at: parentDirectory, withIntermediateDirectories: true)

        if fileManager.fileExists(atPath: destinationURL.path) {
            try fileManager.removeItem(at: destinationURL)
        }

        fileManager.createFile(atPath: destinationURL.path, contents: nil)

        let inputHandle = try FileHandle(forReadingFrom: originalURL)
        let outputHandle = try FileHandle(forWritingTo: destinationURL)
        defer {
            try? inputHandle.close()
            try? outputHandle.close()
        }

        while true {
            autoreleasepool {
                // Keep the chunk size modest to avoid long blocking writes through the mounted path.
            }
            let data = try inputHandle.read(upToCount: 256 * 1024) ?? Data()
            if data.isEmpty {
                break
            }
            try outputHandle.write(contentsOf: data)
        }
    }

    private func relativePathForCapture(originalURL: URL, mediaRoot: URL) -> String {
        let originalComponents = originalURL.standardizedFileURL.pathComponents
        let rootComponents = mediaRoot.standardizedFileURL.pathComponents

        if originalComponents.count > rootComponents.count,
           Array(originalComponents.prefix(rootComponents.count)) == rootComponents {
            let relativeComponents = originalComponents.dropFirst(rootComponents.count)
            let relativePath = NSString.path(withComponents: Array(relativeComponents))
            if !relativePath.isEmpty {
                return relativePath
            }
        }

        let fallbackPath = NSString.path(withComponents: [
            originalURL.deletingLastPathComponent().lastPathComponent,
            originalURL.lastPathComponent
        ])
        debug("[scan] relative path fallback used for source=\(originalURL.path) fallback=\(fallbackPath)")
        return fallbackPath
    }

    private func writeCaptureManifest(entries: [CapturedFileManifestEntry], to manifestURL: URL) throws {
        let manifest = CapturedFileManifest(generatedAt: Date(), entries: entries)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(manifest)
        try data.write(to: manifestURL, options: .atomic)
    }

    private func inspectFilesystemEnumeration(at mediaRoot: URL) -> MediaRootEnumerationDiagnostics {
        let fileManager = FileManager.default
        var isDirectoryObj = ObjCBool(false)
        let exists = fileManager.fileExists(atPath: mediaRoot.path, isDirectory: &isDirectoryObj)
        let isDirectory = exists && isDirectoryObj.boolValue

        var immediateChildNames: [String] = []
        var immediateChildCount = 0
        var hasFxxFolders = false

        if isDirectory {
            do {
                let children = try fileManager.contentsOfDirectory(
                    at: mediaRoot,
                    includingPropertiesForKeys: [.isDirectoryKey],
                    options: [.skipsHiddenFiles]
                )
                immediateChildCount = children.count
                immediateChildNames = children
                    .map(\.lastPathComponent)
                    .sorted()
                    .prefix(20)
                    .map { $0 }

                hasFxxFolders = children.contains { url in
                    url.lastPathComponent.range(of: #"^F\d\d$"#, options: .regularExpression) != nil
                }
            } catch {
                immediateChildCount = 0
                immediateChildNames = ["<contentsOfDirectory failed: \(error.localizedDescription)>"]
            }
        }

        var recursiveItemCount = 0
        var recursiveSamplePaths: [String] = []
        var recursiveFileCount = 0
        var recursiveDirectoryCount = 0
        var extensionCounts: [String: Int] = [:]

        if isDirectory {
            if let enumerator = fileManager.enumerator(
                at: mediaRoot,
                includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) {
                while let item = enumerator.nextObject() as? URL {
                    recursiveItemCount += 1
                    if recursiveSamplePaths.count < 20 {
                        recursiveSamplePaths.append(item.path)
                    }

                    let values = try? item.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey])
                    let isRegularFile = values?.isRegularFile ?? false
                    let isDir = values?.isDirectory ?? false

                    if isRegularFile {
                        recursiveFileCount += 1
                        let ext = item.pathExtension.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                        let key = ext.isEmpty ? "(no extension)" : ext
                        extensionCounts[key, default: 0] += 1
                    } else if isDir {
                        recursiveDirectoryCount += 1
                    }
                }
            }
        }

        let recursiveComposition: String
        if recursiveItemCount == 0 {
            recursiveComposition = "nothing"
        } else if recursiveFileCount > 0 && recursiveDirectoryCount == 0 {
            recursiveComposition = "files only"
        } else if recursiveDirectoryCount > 0 && recursiveFileCount == 0 {
            recursiveComposition = "directories only"
        } else if recursiveDirectoryCount > 0 && recursiveFileCount > 0 {
            recursiveComposition = "mixed"
        } else {
            recursiveComposition = "unknown"
        }

        let hasFxxFoldersWithoutFiles = hasFxxFolders && recursiveFileCount == 0

        return MediaRootEnumerationDiagnostics(
            exists: exists,
            isDirectory: isDirectory,
            immediateChildCount: immediateChildCount,
            immediateChildNames: immediateChildNames,
            recursiveItemCount: recursiveItemCount,
            recursiveSamplePaths: recursiveSamplePaths,
            recursiveFileCount: recursiveFileCount,
            recursiveDirectoryCount: recursiveDirectoryCount,
            recursiveComposition: recursiveComposition,
            hasFxxFoldersWithoutFiles: hasFxxFoldersWithoutFiles,
            extensionCounts: extensionCounts
        )
    }

    private func audioCandidateCount(from extensionCounts: [String: Int]) -> Int {
        var total = 0
        for (ext, count) in extensionCounts where audioExtensions.contains(ext) {
            total += count
        }
        return total
    }

    private func logEnumerationDiagnostics(context: String, mediaRoot: URL, diagnostics: MediaRootEnumerationDiagnostics) {
        debug("[\(context)] media root: \(mediaRoot.path)")
        debug("[\(context)] fileExists(atPath:): \(diagnostics.exists)")
        debug("[\(context)] isDirectory: \(diagnostics.isDirectory)")
        debug("[\(context)] immediate child count: \(diagnostics.immediateChildCount)")
        debug("[\(context)] first 20 immediate child names: \(diagnostics.immediateChildNames)")
        debug("[\(context)] recursive item count: \(diagnostics.recursiveItemCount)")
        debug("[\(context)] first 20 recursive paths: \(diagnostics.recursiveSamplePaths)")
        debug("[\(context)] recursive composition: \(diagnostics.recursiveComposition)")
        if diagnostics.hasFxxFoldersWithoutFiles {
            debug("[\(context)] detected Fxx folders but no files were found recursively")
        }
        let extensionSummary = diagnostics.extensionCounts.sorted { lhs, rhs in
            if lhs.value == rhs.value { return lhs.key < rhs.key }
            return lhs.value > rhs.value
        }.prefix(20).map { "\($0.key)=\($0.value)" }
        debug("[\(context)] extensions found: \(extensionSummary)")
    }

    private func debug(_ message: String) {
        print("[DirectDeviceLibraryService] \(message)")
    }

    private func sampleMediaLikePaths(from root: URL) -> [String] {
        let fileManager = FileManager.default
        let enumerator = fileManager.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])
        var samples: [String] = []

        while let item = enumerator?.nextObject() as? URL {
            let lower = item.path.lowercased()
            if lower.contains("media") || lower.contains("music") || lower.contains("itunes") {
                samples.append(item.path)
            }
            if samples.count >= 12 { break }
        }

        return samples
    }

    private func locateMediaLibraryRoot(in mountPoint: URL) -> URL? {
        let candidates = [
            "iTunes_Control/Music",
            "Media/iTunes_Control/Music"
        ]

        for relative in candidates {
            let candidate = mountPoint.appendingPathComponent(relative, isDirectory: true)
            if FileManager.default.fileExists(atPath: candidate.path) {
                return candidate
            }
        }

        return nil
    }

    private func detectConnectedDevice(preferred: ConnectedDevice?) throws -> (udid: String, name: String)? {
        if let preferred {
            let name = resolveDeviceName(udid: preferred.id) ?? preferred.name
            return (preferred.id, name)
        }

        guard let ideviceIDPath = BridgeToolsStatus.findTool("idevice_id") else {
            return nil
        }

        let output = runProcess(ideviceIDPath, arguments: ["-l"])
        guard output.exitCode == 0 else { return nil }

        let firstUDID = output.stdout
            .split(separator: "\n")
            .map(String.init)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first(where: { !$0.isEmpty })

        guard let udid = firstUDID else { return nil }
        let name = resolveDeviceName(udid: udid) ?? "iOS device"
        return (udid, name)
    }

    private func resolveDeviceName(udid: String) -> String? {
        guard let ideviceInfoPath = BridgeToolsStatus.findTool("ideviceinfo") else { return nil }

        let output = runProcess(ideviceInfoPath, arguments: ["-u", udid, "-k", "DeviceName"])
        guard output.exitCode == 0 else { return nil }
        let trimmed = output.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func validateTrust(udid: String) -> Bool {
        guard let idevicePairPath = BridgeToolsStatus.findTool("idevicepair") else { return false }

        let output = runProcess(idevicePairPath, arguments: ["-u", udid, "validate"])
        if output.exitCode == 0 { return true }

        let combined = "\(output.stdout)\n\(output.stderr)".lowercased()
        return combined.contains("success") || combined.contains("valid")
    }

    private func mountDevice(udid: String, mountPoint: URL) -> Bool {
        guard let ifusePath = BridgeToolsStatus.findTool("ifuse") else { return false }

        let result = runProcess(ifusePath, arguments: ["--udid", udid, mountPoint.path])
        if result.exitCode == 0 {
            return true
        }

        // Alternate invocation for some ifuse builds.
        let alt = runProcess(ifusePath, arguments: [mountPoint.path, "--udid", udid])
        return alt.exitCode == 0
    }

    private func unmountDevice(_ mountPoint: URL) -> Bool {
        if let umountPath = BridgeToolsStatus.findTool("umount") {
            let result = runProcess(umountPath, arguments: [mountPoint.path])
            if result.exitCode == 0 { return true }
        }

        if let diskutilPath = BridgeToolsStatus.findTool("diskutil") {
            let result = runProcess(diskutilPath, arguments: ["unmount", mountPoint.path])
            return result.exitCode == 0
        }

        return false
    }

    private func makeMountPoint() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ios-media-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func cleanupMountPoint(_ mountPoint: URL) {
        try? FileManager.default.removeItem(at: mountPoint)
    }

    private func runProcess(_ executable: String, arguments: [String]) -> ProcessOutput {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments

        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return ProcessOutput(exitCode: -1, stdout: "", stderr: error.localizedDescription)
        }

        let out = String(data: stdout.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let err = String(data: stderr.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        return ProcessOutput(exitCode: Int(process.terminationStatus), stdout: out, stderr: err)
    }
}

private struct MediaRootEnumerationDiagnostics {
    let exists: Bool
    let isDirectory: Bool
    let immediateChildCount: Int
    let immediateChildNames: [String]
    let recursiveItemCount: Int
    let recursiveSamplePaths: [String]
    let recursiveFileCount: Int
    let recursiveDirectoryCount: Int
    let recursiveComposition: String
    let hasFxxFoldersWithoutFiles: Bool
    let extensionCounts: [String: Int]
}

private struct ID3ParseResult {
    let parserUsed: String
    let status: ID3ParseStatus
}

private enum ID3ParseStatus {
    case parsed(ParsedLocalMetadata)
    case failed(String)
}

private struct DecodedID3TextFrame {
    let text: String?
    let unsupportedEncoding: Bool
}

private struct ParsedLocalMetadata {
    var artist: String?
    var albumArtist: String?
    var album: String?
    var title: String?
    var trackNumber: Int?
    var discNumber: Int?
    var genre: String?
    var composer: String?

    var isEmpty: Bool {
        [artist, albumArtist, album, title, genre, composer].allSatisfy { value in
            guard let value else { return true }
            return value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        } && trackNumber == nil && discNumber == nil
    }
}

private struct CapturedFileManifest: Encodable {
    let generatedAt: Date
    let entries: [CapturedFileManifestEntry]
}

private struct CapturedFileManifestEntry: Encodable {
    let originalDevicePath: String
    let localCopiedPath: String
    let fileExtension: String
    let fileSize: Int64
    let timestamp: Date
}

private struct BridgeToolsStatus {
    let available: [String]
    let missing: [String]

    var hasPairingTools: Bool {
        missing.contains("idevicepair") == false
    }

    var hasMountTools: Bool {
        missing.contains("ifuse") == false
    }

    static func detect() -> BridgeToolsStatus {
        let required = ["idevice_id", "idevicepair", "ideviceinfo", "ifuse"]
        let available = required.filter { findTool($0) != nil }
        let missing = required.filter { findTool($0) == nil }
        return BridgeToolsStatus(available: available, missing: missing)
    }

    static func findTool(_ name: String) -> String? {
        let commonPaths = [
            "/opt/homebrew/bin/\(name)",
            "/usr/local/bin/\(name)",
            "/usr/bin/\(name)",
            "/bin/\(name)",
            "/usr/sbin/\(name)",
            "/sbin/\(name)"
        ]

        for path in commonPaths where FileManager.default.isExecutableFile(atPath: path) {
            return path
        }

        let whichProcess = Process()
        whichProcess.executableURL = URL(fileURLWithPath: "/usr/bin/which")
        whichProcess.arguments = [name]
        let output = Pipe()
        whichProcess.standardOutput = output
        whichProcess.standardError = Pipe()

        do {
            try whichProcess.run()
            whichProcess.waitUntilExit()
            guard whichProcess.terminationStatus == 0 else { return nil }
            let data = output.fileHandleForReading.readDataToEndOfFile()
            let found = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            if let found, !found.isEmpty, FileManager.default.isExecutableFile(atPath: found) {
                return found
            }
        } catch {
            return nil
        }

        return nil
    }
}

private extension Array where Element == AVMetadataItem {
    func stringValue(forFirstOf identifiers: [AVMetadataIdentifier]) -> String? {
        for identifier in identifiers {
            if let value = first(where: { $0.identifier == identifier })?.stringValue,
               !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return value
            }
        }
        return nil
    }

    func intValue(forFirstOf identifiers: [AVMetadataIdentifier]) -> Int? {
        for identifier in identifiers {
            guard let raw = first(where: { $0.identifier == identifier })?.stringValue else { continue }
            let digits = raw.split(separator: "/").first.map(String.init) ?? raw
            let trimmed = digits.trimmingCharacters(in: .whitespacesAndNewlines)
            if let value = Int(trimmed) {
                return value
            }
        }
        return nil
    }
}

private struct ProcessOutput {
    let exitCode: Int
    let stdout: String
    let stderr: String
}
