import Foundation

struct ImportProgress: Equatable {
    var total: Int = 0
    var processed: Int = 0
    var currentFileName: String?

    var fractionCompleted: Double {
        guard total > 0 else { return 0 }
        return Double(processed) / Double(total)
    }
}

struct ExportProgress: Equatable {
    var total: Int = 0
    var processed: Int = 0
    var succeeded: Int = 0
    var failed: Int = 0
    var skipped: Int = 0
    var currentTrackTitle: String?

    var fractionCompleted: Double {
        guard total > 0 else { return 0 }
        return Double(processed) / Double(total)
    }
}

struct ExportResult {
    let progress: ExportProgress
    let outputRoot: URL
    let logFile: URL?
}

enum ExportDuplicateStrategy: String, CaseIterable, Identifiable {
    case rename
    case skip
    case overwrite

    var id: String { rawValue }
}

enum SidebarSection: String, CaseIterable, Identifiable {
    case allTracks = "All Tracks"
    case exportLog = "Export Log"

    var id: String { rawValue }
}
