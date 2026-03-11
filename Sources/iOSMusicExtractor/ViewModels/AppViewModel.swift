import AppKit
import Foundation
import SwiftUI

@MainActor
final class AppViewModel: ObservableObject {
    @Published var deviceState: DeviceConnectionState = .searching
    @Published var connectionStatusText: String = "No device connected"
    @Published var tracks: [TrackMetadata] = []
    @Published var selectedTrackIDs: Set<TrackMetadata.ID> = []
    @Published var selectedSidebar: SidebarSection = .allTracks
    @Published var selectedArtistFilter: String = "All Artists"
    @Published var selectedAlbumFilter: String = "All Albums"
    @Published var selectedGenreFilter: String = "All Genres"
    @Published var searchText: String = ""
    @Published var exportRoot: URL?
    @Published var importProgress: ImportProgress = .init()
    @Published var exportProgress: ExportProgress = .init()
    @Published var isExporting = false
    @Published var isScanning = false
    @Published var isDiagnosing = false
    @Published var isCleaningTemporaryFiles = false
    @Published var diagnosticReport: LibraryDiagnosticReport?
    @Published var statusMessage: String = "Ready"
    @Published var duplicateStrategy: ExportDuplicateStrategy = .rename
    @Published var sortOrder: [KeyPathComparator<TrackMetadata>] = [
        .init(\.artist, order: .forward),
        .init(\.album, order: .forward),
        .init(\.title, order: .forward)
    ]

    private let deviceService: DeviceDetectionService
    private let scanService: LibraryScanService
    private let diagnosticService: LibraryDiagnosticService
    private let exportService: ExportService
    let loggingService: LoggingService
    private(set) var hasSuccessfulDiagnostic = false
    private(set) var hasLoadedLibrary = false

    init(
        deviceService: DeviceDetectionService,
        scanService: LibraryScanService,
        diagnosticService: LibraryDiagnosticService,
        exportService: ExportService,
        loggingService: LoggingService
    ) {
        self.deviceService = deviceService
        self.scanService = scanService
        self.diagnosticService = diagnosticService
        self.exportService = exportService
        self.loggingService = loggingService

        deviceService.onStateChange = { [weak self] state in
            Task { @MainActor in
                self?.deviceState = state
                self?.loggingService.log(.info, "Device state changed: \(state.statusLine)")
            }
        }

        if let progressReporter = scanService as? LibraryScanProgressReporting {
            progressReporter.onImportProgress = { [weak self] progress in
                Task { @MainActor in
                    self?.importProgress = progress
                    guard let self else { return }
                    if progress.total > 0 {
                        self.statusMessage = progress.processed >= progress.total
                            ? "Import completed: \(progress.processed) tracks"
                            : "Importing library: \(progress.processed)/\(progress.total)"
                    }
                }
            }
        }
    }

    var diagnosticOutputText: String {
        diagnosticReport?.formattedText ?? "No diagnostic report yet. Run Diagnostic Scan."
    }

    var selectedCount: Int {
        selectedTrackIDs.count
    }

    var canRunDiagnosticScan: Bool {
        !isScanning && !isExporting && !isDiagnosing && !isCleaningTemporaryFiles
    }

    var canLoadLibrary: Bool {
        hasSuccessfulDiagnostic && !isScanning && !isExporting && !isDiagnosing && !isCleaningTemporaryFiles
    }

    var canExportLibrary: Bool {
        hasLoadedLibrary && exportRoot != nil && !isScanning && !isExporting && !isDiagnosing && !isCleaningTemporaryFiles
    }

    var filteredTracks: [TrackMetadata] {
        var result = tracks

        if selectedArtistFilter != "All Artists" {
            result = result.filter { $0.artist == selectedArtistFilter }
        }

        if selectedAlbumFilter != "All Albums" {
            result = result.filter { $0.album == selectedAlbumFilter }
        }

        if selectedGenreFilter != "All Genres" {
            result = result.filter { ($0.genre ?? "Unknown Genre") == selectedGenreFilter }
        }

        if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let needle = searchText.lowercased()
            result = result.filter {
                $0.artist.lowercased().contains(needle)
                    || $0.album.lowercased().contains(needle)
                    || $0.title.lowercased().contains(needle)
                    || ($0.genre?.lowercased().contains(needle) ?? false)
            }
        }

        return result.sorted(using: sortOrder)
    }

    var artistOptions: [String] {
        ["All Artists"] + Array(Set(tracks.map(\.artist))).sorted()
    }

    var albumOptions: [String] {
        ["All Albums"] + Array(Set(tracks.map(\.album))).sorted()
    }

    var genreOptions: [String] {
        let genres = tracks.map { $0.genre ?? "Unknown Genre" }
        return ["All Genres"] + Array(Set(genres)).sorted()
    }

    var logEntries: [LogEntry] {
        loggingService.entries.reversed()
    }

    func startMonitoring() {
        deviceService.start()
    }

    func stopMonitoring() {
        deviceService.stop()
    }

    func scanLibrary() {
        guard canLoadLibrary else { return }
        isScanning = true
        importProgress = .init()
        statusMessage = "Scanning library..."
        loggingService.log(.info, "Library scan started")
        loggingService.log(.info, "selected scan service: \(String(describing: type(of: scanService)))")
        loggingService.log(.info, "fallback service invoked: false (legacy disabled for iOS flow)")

        Task {
            defer { Task { @MainActor in self.isScanning = false } }
            do {
                let scanned = try await scanService.scan(device: currentConnectedDevice)
                await MainActor.run {
                    self.tracks = scanned.sorted(by: { ($0.artist, $0.album, $0.title) < ($1.artist, $1.album, $1.title) })
                    self.selectedTrackIDs.removeAll()
                    self.resetFiltersIfNeeded()
                    self.hasLoadedLibrary = true
                    self.importProgress = ImportProgress(total: self.tracks.count, processed: self.tracks.count, currentFileName: nil)
                    self.statusMessage = "Import completed: \(self.tracks.count) tracks"
                    self.loggingService.log(.info, "Library scan completed. Found \(self.tracks.count) track(s)")
                    self.loggingService.log(.info, "rows assigned to tracks: \(self.tracks.count)")
                }
            } catch {
                await MainActor.run {
                    self.hasLoadedLibrary = false
                    self.importProgress = .init()
                    self.statusMessage = error.localizedDescription
                    self.loggingService.log(.error, "Library scan failed: \(error.localizedDescription)")
                }
            }
        }
    }

    func runDiagnosticScan() {
        guard canRunDiagnosticScan else { return }
        isDiagnosing = true
        statusMessage = "Running diagnostic scan..."
        loggingService.log(.info, "Diagnostic scan started")

        Task {
            defer { Task { @MainActor in self.isDiagnosing = false } }
            do {
                let report = try await diagnosticService.diagnose(device: currentConnectedDevice)
                await MainActor.run {
                    self.diagnosticReport = report
                    self.hasSuccessfulDiagnostic = report.deviceDetected && report.mediaLibraryAccessible
                    self.hasLoadedLibrary = false
                    self.connectionStatusText = report.deviceDetected
                        ? (report.deviceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Device connected" : "Connected: \(report.deviceName)")
                        : "No device connected"
                    self.statusMessage = report.summary
                    self.loggingService.log(.info, "Diagnostic scan completed. \(report.summary)")
                    if report.backupCoverageInsufficient {
                        self.loggingService.log(.warning, "Direct media coverage is insufficient; direct paired-device extraction may still be limited in this environment.")
                    }
                }
            } catch {
                await MainActor.run {
                    self.hasSuccessfulDiagnostic = false
                    self.hasLoadedLibrary = false
                    self.connectionStatusText = "No device connected"
                    self.statusMessage = "Diagnostic scan failed: \(error.localizedDescription)"
                    self.loggingService.log(.error, "Diagnostic scan failed: \(error.localizedDescription)")
                }
            }
        }
    }

    func copyDiagnosticOutput() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(diagnosticOutputText, forType: .string)
        statusMessage = "Diagnostic output copied to clipboard"
    }

    func exportDiagnosticReport() {
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "iOSMusicExtractorDiagnosticReport.txt"
        panel.allowedContentTypes = [.plainText]

        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            try diagnosticOutputText.write(to: url, atomically: true, encoding: .utf8)
            statusMessage = "Diagnostic report exported: \(url.path)"
        } catch {
            statusMessage = "Failed to export diagnostic report: \(error.localizedDescription)"
            loggingService.log(.error, "Failed exporting diagnostic report: \(error.localizedDescription)")
        }
    }

    func clearTemporaryFiles() {
        guard !isCleaningTemporaryFiles else { return }
        isCleaningTemporaryFiles = true
        statusMessage = "Clearing temporary files..."

        Task.detached(priority: .utility) {
            let result = Self.performTemporaryCleanup()
            await MainActor.run {
                self.isCleaningTemporaryFiles = false
                for warning in result.warnings {
                    self.loggingService.log(.warning, warning)
                }
                self.loggingService.log(.info, "Temporary cleanup finished. ifuse terminated=\(result.killedProcessCount), mounts released=\(result.unmountedCount), items removed=\(result.removedCount)")

                if !result.warnings.isEmpty {
                    self.statusMessage = "Temporary file cleanup completed with warnings"
                } else if result.totalActions == 0 {
                    self.statusMessage = "No temporary files found"
                } else {
                    self.statusMessage = "Temporary files cleared: \(result.totalActions) items removed"
                }
            }
        }
    }

    func openExportFolder() {
        guard let exportRoot else {
            statusMessage = "No export folder selected"
            return
        }

        NSWorkspace.shared.open(exportRoot)
        statusMessage = "Opened export folder: \(exportRoot.path)"
    }

    func setExportRoot(_ folder: URL) {
        exportRoot = folder
        UserDefaults.standard.set(folder.path, forKey: "lastExportRootPath")
        statusMessage = "Export folder: \(folder.path)"
    }

    func restoreLastExportRoot() {
        guard let path = UserDefaults.standard.string(forKey: "lastExportRootPath") else { return }
        exportRoot = URL(fileURLWithPath: path)
    }

    func setTableSelection(_ newSelection: Set<TrackMetadata.ID>) {
        guard newSelection != selectedTrackIDs else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.selectedTrackIDs != newSelection else { return }
            self.selectedTrackIDs = newSelection
        }
    }

    func setSelection(for track: TrackMetadata, isSelected: Bool) {
        var updated = selectedTrackIDs
        if isSelected {
            updated.insert(track.id)
        } else {
            updated.remove(track.id)
        }
        setTableSelection(updated)
    }

    func selectAllVisible() {
        selectedTrackIDs.formUnion(filteredTracks.map(\.id))
    }

    func selectAllTracks() {
        selectedTrackIDs = Set(tracks.map(\.id))
    }

    func clearSelection() {
        selectedTrackIDs.removeAll()
    }

    func exportSelected() {
        guard canExportLibrary else { return }
        let selectedTracks = tracks.filter { selectedTrackIDs.contains($0.id) }
        startExport(tracks: selectedTracks)
    }

    func exportAll() {
        guard canExportLibrary else { return }
        startExport(tracks: tracks)
    }

    private var currentConnectedDevice: ConnectedDevice? {
        if case .connected(let connected) = deviceState {
            return connected
        }
        return nil
    }

    private func startExport(tracks: [TrackMetadata]) {
        guard !isExporting else { return }
        guard let exportRoot else {
            statusMessage = "Choose an export folder first"
            return
        }

        isExporting = true
        exportProgress = .init(total: tracks.count)
        statusMessage = "Export running..."

        Task {
            defer { Task { @MainActor in self.isExporting = false } }
            do {
                let result = try await exportService.export(
                    tracks: tracks,
                    destinationRoot: exportRoot,
                    duplicateStrategy: duplicateStrategy,
                    onProgress: { [weak self] progress in
                        Task { @MainActor in
                            self?.exportProgress = progress
                        }
                    }
                )
                await MainActor.run {
                    self.exportProgress = result.progress
                    let summary = "Export completed. Success: \(result.progress.succeeded), Skipped: \(result.progress.skipped), Failed: \(result.progress.failed)"
                    self.statusMessage = summary
                }
            } catch {
                await MainActor.run {
                    self.statusMessage = "Export failed: \(error.localizedDescription)"
                    self.loggingService.log(.error, "Export failed: \(error.localizedDescription)")
                }
            }
        }
    }

    private func resetFiltersIfNeeded() {
        if !artistOptions.contains(selectedArtistFilter) {
            selectedArtistFilter = "All Artists"
        }
        if !albumOptions.contains(selectedAlbumFilter) {
            selectedAlbumFilter = "All Albums"
        }
        if !genreOptions.contains(selectedGenreFilter) {
            selectedGenreFilter = "All Genres"
        }
    }

    private nonisolated static func performTemporaryCleanup() -> TempCleanupResult {
        let fileManager = FileManager.default
        let tempDirectory = fileManager.temporaryDirectory
        let captureRootNames = ["iOSMusicExtractor-Captures", "iPodTouchMusicExporter-Captures"]
        let mountPrefixes = ["ios-media-", "ipodtouch-media-"]

        var removedCount = 0
        var unmountedCount = 0
        var killedProcessCount = 0
        var warnings: [String] = []

        let tempItems = (try? fileManager.contentsOfDirectory(at: tempDirectory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        let appMountFolders = tempItems.filter { item in
            mountPrefixes.contains(where: { item.lastPathComponent.hasPrefix($0) })
        }
        let mountPaths = Set(appMountFolders.map(\.path))

        killedProcessCount = terminateLingeringIfuseProcesses(forMountPaths: mountPaths, warnings: &warnings)

        for mountFolder in appMountFolders where forceUnmountIfNeeded(mountFolder, warnings: &warnings) {
            unmountedCount += 1
        }

        for rootName in captureRootNames {
            let captureRoot = tempDirectory.appendingPathComponent(rootName, isDirectory: true)
            guard fileManager.fileExists(atPath: captureRoot.path) else { continue }
            do {
                try fileManager.removeItem(at: captureRoot)
                removedCount += 1
            } catch {
                warnings.append("Failed clearing capture root \(captureRoot.path): \(error.localizedDescription)")
            }
        }

        for mountFolder in appMountFolders where fileManager.fileExists(atPath: mountFolder.path) {
            do {
                try fileManager.removeItem(at: mountFolder)
                removedCount += 1
            } catch {
                warnings.append("Failed clearing temp mount folder \(mountFolder.path): \(error.localizedDescription)")
            }
        }

        return TempCleanupResult(
            removedCount: removedCount,
            unmountedCount: unmountedCount,
            killedProcessCount: killedProcessCount,
            warnings: warnings
        )
    }

    private nonisolated static func terminateLingeringIfuseProcesses(forMountPaths mountPaths: Set<String>, warnings: inout [String]) -> Int {
        guard !mountPaths.isEmpty else { return 0 }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-ax", "-o", "pid=", "-o", "command="]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = Pipe()

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            warnings.append("Failed listing ifuse processes: \(error.localizedDescription)")
            return 0
        }

        let data = output.fileHandleForReading.readDataToEndOfFile()
        let listing = String(data: data, encoding: .utf8) ?? ""
        var terminated = 0

        for line in listing.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.contains("ifuse") else { continue }
            guard mountPaths.contains(where: { trimmed.contains($0) }) else { continue }

            let parts = trimmed.split(maxSplits: 1, whereSeparator: { $0.isWhitespace })
            guard let pidPart = parts.first, let pid = Int(pidPart) else { continue }

            let killProcess = Process()
            killProcess.executableURL = URL(fileURLWithPath: "/bin/kill")
            killProcess.arguments = ["-TERM", String(pid)]
            do {
                try killProcess.run()
                killProcess.waitUntilExit()
                if killProcess.terminationStatus == 0 {
                    terminated += 1
                }
            } catch {
                warnings.append("Failed terminating ifuse pid=\(pid): \(error.localizedDescription)")
            }
        }

        return terminated
    }

    private nonisolated static func forceUnmountIfNeeded(_ mountFolder: URL, warnings: inout [String]) -> Bool {
        let commands: [(String, [String])] = [
            ("/usr/sbin/diskutil", ["unmount", "force", mountFolder.path]),
            ("/sbin/umount", ["-f", mountFolder.path]),
            ("/sbin/umount", [mountFolder.path])
        ]

        for (executable, arguments) in commands where FileManager.default.isExecutableFile(atPath: executable) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            process.standardOutput = Pipe()
            process.standardError = Pipe()

            do {
                try process.run()
                process.waitUntilExit()
                if process.terminationStatus == 0 {
                    return true
                }
            } catch {
                warnings.append("Failed unmount command \(executable) for \(mountFolder.path): \(error.localizedDescription)")
            }
        }

        return false
    }
}

private struct TempCleanupResult {
    let removedCount: Int
    let unmountedCount: Int
    let killedProcessCount: Int
    let warnings: [String]

    var totalActions: Int {
        removedCount + unmountedCount + killedProcessCount
    }
}
