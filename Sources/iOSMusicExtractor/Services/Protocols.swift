import Foundation

protocol DeviceDetectionService: AnyObject {
    var onStateChange: ((DeviceConnectionState) -> Void)? { get set }
    func start()
    func stop()
}

protocol LibraryScanService {
    func scan(device: ConnectedDevice?) async throws -> [TrackMetadata]
}

protocol LibraryScanProgressReporting: AnyObject {
    var onImportProgress: ((ImportProgress) -> Void)? { get set }
}

protocol LibraryDiagnosticService {
    func diagnose(device: ConnectedDevice?) async throws -> LibraryDiagnosticReport
}

protocol ExportService {
    func export(
        tracks: [TrackMetadata],
        destinationRoot: URL,
        duplicateStrategy: ExportDuplicateStrategy,
        onProgress: @escaping @Sendable (ExportProgress) -> Void
    ) async throws -> ExportResult
}

protocol LoggingService: AnyObject {
    var entries: [LogEntry] { get }
    func log(_ level: LogLevel, _ message: String)
    func writeExportLogFileIfNeeded(in destinationRoot: URL) throws -> URL?
}

protocol MetadataTagWriter {
    func applyMetadata(from track: TrackMetadata, to outputURL: URL) throws
}

enum ScanError: LocalizedError {
    case adapterUnavailable
    case unreadableDevice(String)
    case unsupported(String)

    var errorDescription: String? {
        switch self {
        case .adapterUnavailable:
            return "No low-level scanner adapter is configured."
        case .unreadableDevice(let reason):
            return "Connected iOS device cannot be read: \(reason)"
        case .unsupported(let reason):
            return reason
        }
    }
}

enum ExportError: LocalizedError {
    case emptySelection
    case cannotCreateDestination(URL)

    var errorDescription: String? {
        switch self {
        case .emptySelection:
            return "No tracks selected for export."
        case .cannotCreateDestination(let url):
            return "Cannot create export destination: \(url.path)"
        }
    }
}
