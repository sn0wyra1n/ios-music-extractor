import SwiftUI

struct ContentView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var showExportAllConfirmation = false

    private let diagnosticColor = Color(red: 173.0 / 255.0, green: 216.0 / 255.0, blue: 230.0 / 255.0)
    private let loadLibraryColor = Color(red: 20.0 / 255.0, green: 43.0 / 255.0, blue: 86.0 / 255.0)
    private let neutralButtonColor = Color(red: 54.0 / 255.0, green: 58.0 / 255.0, blue: 64.0 / 255.0)
    private let exportSelectedColor = Color(red: 25.0 / 255.0, green: 107.0 / 255.0, blue: 36.0 / 255.0)
    private let exportAllColor = Color(red: 0.0 / 255.0, green: 176.0 / 255.0, blue: 80.0 / 255.0)

    var body: some View {
        NavigationSplitView {
            List(SidebarSection.allCases, selection: $viewModel.selectedSidebar) { section in
                Text(section.rawValue)
                    .tag(section)
            }
            .navigationTitle("Library")
        } detail: {
            VStack(spacing: 10) {
                header
                if viewModel.selectedSidebar == .exportLog {
                    ExportLogView(viewModel: viewModel)
                } else {
                    filterBar
                    diagnosticPanel
                    TrackTableView(viewModel: viewModel)
                }
                statusAndProgress
            }
            .padding(10)
            .navigationTitle(viewModel.selectedSidebar.rawValue)
        }
        .frame(minWidth: 1200, minHeight: 760)
        .alert("Export all tracks?", isPresented: $showExportAllConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Export All", role: .destructive) {
                viewModel.exportAll()
            }
        } message: {
            Text("This will export the full library to the selected folder.")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("iOS Music Extractor")
                        .font(.headline)
                    Text(viewModel.connectionStatusText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            HStack(spacing: 8) {
                Button(viewModel.isDiagnosing ? "Diagnostic Running..." : "Diagnostic Scan") {
                    viewModel.runDiagnosticScan()
                }
                .buttonStyle(.borderedProminent)
                .tint(diagnosticColor)
                .disabled(!viewModel.canRunDiagnosticScan)

                Button(viewModel.isScanning ? "Loading..." : "Load Library") {
                    viewModel.scanLibrary()
                }
                .buttonStyle(.borderedProminent)
                .tint(loadLibraryColor)
                .disabled(!viewModel.canLoadLibrary)

                Button("Choose Export Folder") {
                    if let folder = FolderPicker.chooseFolder() {
                        viewModel.setExportRoot(folder)
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(neutralButtonColor)
                .disabled(viewModel.isExporting)

                Button("Export Selected") {
                    viewModel.exportSelected()
                }
                .buttonStyle(.borderedProminent)
                .tint(exportSelectedColor)
                .disabled(!viewModel.canExportLibrary || viewModel.selectedCount == 0)

                Button("Export All") {
                    showExportAllConfirmation = true
                }
                .buttonStyle(.borderedProminent)
                .tint(exportAllColor)
                .disabled(!viewModel.canExportLibrary || viewModel.tracks.isEmpty)

                Picker("Duplicates", selection: $viewModel.duplicateStrategy) {
                    Text("Rename").tag(ExportDuplicateStrategy.rename)
                    Text("Skip").tag(ExportDuplicateStrategy.skip)
                    Text("Overwrite").tag(ExportDuplicateStrategy.overwrite)
                }
                .pickerStyle(.menu)
                .frame(width: 140)

                Spacer()

                Text(viewModel.exportRoot?.path ?? "No export folder selected")
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Button("Open Export Folder") {
                    viewModel.openExportFolder()
                }
                .buttonStyle(.borderedProminent)
                .tint(neutralButtonColor)
                .disabled(viewModel.exportRoot == nil)
            }
        }
    }

    private var filterBar: some View {
        VStack(spacing: 8) {
            TextField("Search artist, album, title, genre", text: $viewModel.searchText)
                .textFieldStyle(.roundedBorder)

            HStack(alignment: .center, spacing: 12) {
                HStack(spacing: 12) {
                    Picker("Artist", selection: $viewModel.selectedArtistFilter) {
                        ForEach(viewModel.artistOptions, id: \.self) { Text($0).tag($0) }
                    }
                    .frame(maxWidth: 320)

                    Picker("Album", selection: $viewModel.selectedAlbumFilter) {
                        ForEach(viewModel.albumOptions, id: \.self) { Text($0).tag($0) }
                    }
                    .frame(maxWidth: 320)

                    Picker("Genre", selection: $viewModel.selectedGenreFilter) {
                        ForEach(viewModel.genreOptions, id: \.self) { Text($0).tag($0) }
                    }
                    .frame(maxWidth: 220)
                }

                Spacer(minLength: 20)

                HStack(spacing: 16) {
                    Text("Tracks: \(viewModel.tracks.count)")
                    Text("Selected: \(viewModel.selectedCount)")
                }
                .font(.subheadline)

                Spacer(minLength: 20)

                HStack(spacing: 8) {
                    Button("All Visible") { viewModel.selectAllVisible() }
                        .buttonStyle(.borderedProminent)
                        .tint(neutralButtonColor)
                    Button("All Tracks") { viewModel.selectAllTracks() }
                        .buttonStyle(.borderedProminent)
                        .tint(neutralButtonColor)
                    Button("Clear") { viewModel.clearSelection() }
                        .buttonStyle(.borderedProminent)
                        .tint(neutralButtonColor)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var diagnosticPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Diagnostic Output")
                    .font(.title3.weight(.semibold))
                Spacer()
                Button("Copy Diagnostic Output") {
                    viewModel.copyDiagnosticOutput()
                }
                .disabled(viewModel.diagnosticReport == nil)

                Button("Export Diagnostic Report") {
                    viewModel.exportDiagnosticReport()
                }
                .disabled(viewModel.diagnosticReport == nil)

                Button("Clear Temporary Files") {
                    viewModel.clearTemporaryFiles()
                }
            }

            ScrollView {
                Text(viewModel.diagnosticOutputText)
                    .font(.system(size: 14, weight: .regular, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(10)
            }
            .frame(minHeight: 210, maxHeight: 260)
            .background(Color.gray.opacity(0.12))
            .cornerRadius(8)
        }
    }

    private var statusAndProgress: some View {
        VStack(alignment: .leading, spacing: 4) {
            if viewModel.isScanning || viewModel.importProgress.total > 0 {
                ProgressView(value: viewModel.importProgress.fractionCompleted) {
                    Text("\(viewModel.importProgress.processed)/\(viewModel.importProgress.total) imported")
                }
                if let current = viewModel.importProgress.currentFileName, !current.isEmpty {
                    Text("Current: \(current)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            } else if viewModel.isExporting || viewModel.exportProgress.total > 0 {
                ProgressView(value: viewModel.exportProgress.fractionCompleted) {
                    Text("\(viewModel.exportProgress.processed)/\(viewModel.exportProgress.total) processed")
                }
                if let current = viewModel.exportProgress.currentTrackTitle {
                    Text("Current: \(current)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Text(viewModel.statusMessage)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}
