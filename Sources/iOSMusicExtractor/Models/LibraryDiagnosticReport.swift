import Foundation

enum BackupFormatClassification: String {
    case manifestDBBased = "Manifest.db-based"
    case manifestPlistBased = "Manifest.plist-based"
    case unknownOrIncomplete = "Unknown/Incomplete"
}

struct LibraryDiagnosticReport {
    let generatedAt: Date
    let deviceName: String
    let deviceIdentifier: String?

    let deviceDetected: Bool
    let deviceTrusted: Bool
    let deviceReadable: Bool
    let mediaLibraryAccessible: Bool

    let availableBridgeTools: [String]
    let missingBridgeTools: [String]

    let selectedSourcePath: String?
    let audioCandidateCount: Int
    let mediaRelatedPathSamples: [String]
    let resolvedAudioFileCount: Int
    let validAudioFileCount: Int

    let mediaRootExists: Bool?
    let mediaRootIsDirectory: Bool?
    let mediaRootImmediateChildCount: Int?
    let mediaRootImmediateChildNames: [String]
    let mediaRootRecursiveItemCount: Int?
    let mediaRootRecursiveSamplePaths: [String]
    let mediaRootRecursiveComposition: String?
    let mediaRootHasFxxFoldersWithoutFiles: Bool?
    let mediaRootExtensionCounts: [(extensionName: String, count: Int)]

    let summary: String

    var backupCoverageInsufficient: Bool {
        !mediaLibraryAccessible || validAudioFileCount == 0
    }

    var formattedText: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"

        var lines: [String] = []
        lines.append("iOS Music Extractor - Diagnostic Report")
        lines.append("Generated at: \(formatter.string(from: generatedAt))")
        lines.append("")
        lines.append("Device")
        lines.append("- Name: \(deviceName)")
        lines.append("- Identifier: \(deviceIdentifier ?? "n/a")")
        lines.append("- Detected: \(yesNo(deviceDetected))")
        lines.append("- Trusted: \(yesNo(deviceTrusted))")
        lines.append("- Readable: \(yesNo(deviceReadable))")
        lines.append("- Media library accessible: \(yesNo(mediaLibraryAccessible))")
        lines.append("")
        lines.append("Bridge Tools")
        lines.append("- Available: \(availableBridgeTools.isEmpty ? "none" : availableBridgeTools.joined(separator: ", "))")
        lines.append("- Missing: \(missingBridgeTools.isEmpty ? "none" : missingBridgeTools.joined(separator: ", "))")
        lines.append("")
        lines.append("Library Access")
        lines.append("- Source path: \(selectedSourcePath ?? "n/a")")
        lines.append("- Audio candidates: \(audioCandidateCount)")
        lines.append("- Resolved files: \(resolvedAudioFileCount)")
        lines.append("- Valid audio files: \(validAudioFileCount)")

        if !mediaRelatedPathSamples.isEmpty {
            lines.append("- Media-like sample paths:")
            lines.append(contentsOf: mediaRelatedPathSamples.map { "  • \($0)" })
        }

        lines.append("")
        lines.append("Filesystem Enumeration (media root)")
        lines.append("- fileExists(atPath:): \(yesNoOptional(mediaRootExists))")
        lines.append("- isDirectory: \(yesNoOptional(mediaRootIsDirectory))")
        lines.append("- Immediate child count: \(intOptional(mediaRootImmediateChildCount))")
        if !mediaRootImmediateChildNames.isEmpty {
            lines.append("- First immediate child names (max 20):")
            lines.append(contentsOf: mediaRootImmediateChildNames.map { "  • \($0)" })
        }
        lines.append("- Recursive item count: \(intOptional(mediaRootRecursiveItemCount))")
        lines.append("- Recursive composition: \(mediaRootRecursiveComposition ?? "n/a")")
        lines.append("- Fxx folders with no files found: \(yesNoOptional(mediaRootHasFxxFoldersWithoutFiles))")

        if !mediaRootRecursiveSamplePaths.isEmpty {
            lines.append("- First recursive paths (max 20):")
            lines.append(contentsOf: mediaRootRecursiveSamplePaths.map { "  • \($0)" })
        }

        if !mediaRootExtensionCounts.isEmpty {
            lines.append("- Distinct file extensions under media root:")
            lines.append(contentsOf: mediaRootExtensionCounts.prefix(20).map { "  • \($0.extensionName): \($0.count)" })
        }

        lines.append("")
        lines.append("Summary")
        lines.append(summary)

        return lines.joined(separator: "\n")
    }

    private func yesNo(_ value: Bool) -> String {
        value ? "yes" : "no"
    }

    private func yesNoOptional(_ value: Bool?) -> String {
        guard let value else { return "n/a" }
        return yesNo(value)
    }

    private func intOptional(_ value: Int?) -> String {
        guard let value else { return "n/a" }
        return String(value)
    }
}
