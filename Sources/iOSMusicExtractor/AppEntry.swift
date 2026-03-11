import AppKit
import SwiftUI

final class AppActivationDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = notification
        NSApp.setActivationPolicy(.regular)

        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            NSRunningApplication.current.activate(options: [.activateAllWindows, .activateIgnoringOtherApps])
        }
    }
}

@main
struct IOSMusicExtractorApp: App {
    @NSApplicationDelegateAdaptor(AppActivationDelegate.self) private var appDelegate
    @StateObject private var viewModel: AppViewModel

    init() {
        let logging = MemoryLoggingService()
        let export = TrackExportService(logging: logging)
        let directDeviceScanner = DirectDeviceLibraryService()
        let device = USBPollingDeviceDetectionService()

        _viewModel = StateObject(wrappedValue: AppViewModel(
            deviceService: device,
            scanService: directDeviceScanner,
            diagnosticService: directDeviceScanner,
            exportService: export,
            loggingService: logging
        ))
    }

    var body: some Scene {
        WindowGroup("iOS Music Extractor") {
            ContentView(viewModel: viewModel)
                .onAppear {
                    viewModel.restoreLastExportRoot()
                    viewModel.startMonitoring()

                    DispatchQueue.main.async {
                        NSApp.activate(ignoringOtherApps: true)
                        NSRunningApplication.current.activate(options: [.activateAllWindows, .activateIgnoringOtherApps])
                    }
                }
                .onDisappear {
                    viewModel.stopMonitoring()
                }
        }
        .defaultSize(width: 1280, height: 800)
    }
}
