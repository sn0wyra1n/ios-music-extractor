import Foundation

enum LogLevel: String {
    case info = "INFO"
    case warning = "WARN"
    case error = "ERROR"
}

struct LogEntry: Identifiable {
    let id = UUID()
    let date: Date
    let level: LogLevel
    let message: String

    var line: String {
        "[\(Self.formatter.string(from: date))] [\(level.rawValue)] \(message)"
    }

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()
}

final class MemoryLoggingService: LoggingService {
    private(set) var entries: [LogEntry] = []

    func log(_ level: LogLevel, _ message: String) {
        entries.append(LogEntry(date: Date(), level: level, message: message))
    }

    func writeExportLogFileIfNeeded(in destinationRoot: URL) throws -> URL? {
        guard !entries.isEmpty else { return nil }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let fileURL = destinationRoot.appendingPathComponent("iOSMusicExtractor-Export-\(formatter.string(from: Date())).log")
        let content = entries.map(\.line).joined(separator: "\n")
        try content.write(to: fileURL, atomically: true, encoding: .utf8)
        return fileURL
    }
}
