import Foundation

final class USBPollingDeviceDetectionService: DeviceDetectionService {
    var onStateChange: ((DeviceConnectionState) -> Void)?

    private var timer: Timer?
    private var latestState: DeviceConnectionState = .searching

    func start() {
        emit(.searching)
        poll()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            self?.poll()
        }
        RunLoop.main.add(timer!, forMode: .common)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func poll() {
        Task {
            let state = await detectDeviceState()
            emit(state)
        }
    }

    private func emit(_ state: DeviceConnectionState) {
        guard state != latestState else { return }
        latestState = state
        onStateChange?(state)
    }

    // Boundary: best-effort discovery via system_profiler JSON. Replace with a dedicated MobileDevice/AFC adapter in production.
    private func detectDeviceState() async -> DeviceConnectionState {
        do {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
            process.arguments = ["SPUSBDataType", "-json"]

            let stdout = Pipe()
            process.standardOutput = stdout
            process.standardError = Pipe()
            try process.run()
            process.waitUntilExit()

            guard process.terminationStatus == 0 else {
                return .unreadable("system_profiler failed with code \(process.terminationStatus)")
            }

            let data = stdout.fileHandleForReading.readDataToEndOfFile()
            guard
                let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                let usb = root["SPUSBDataType"] as? [[String: Any]]
            else {
                return .disconnected
            }

            if let device = findIPod(in: usb) {
                return .connected(device)
            }

            return .disconnected
        } catch {
            return .unreadable(error.localizedDescription)
        }
    }

    private func findIPod(in nodes: [[String: Any]]) -> ConnectedDevice? {
        for node in nodes {
            if let children = node["_items"] as? [[String: Any]], let result = findIPod(in: children) {
                return result
            }
            let name = (node["_name"] as? String) ?? ""
            let model = (node["product_name"] as? String) ?? (node["_name"] as? String)
            let vendor = (node["manufacturer"] as? String) ?? ""
            let lower = "\(name) \(model ?? "") \(vendor)".lowercased()
            if lower.contains("ipod") || (lower.contains("apple") && lower.contains("touch")) {
                let serial = (node["serial_num"] as? String) ?? UUID().uuidString
                return ConnectedDevice(id: serial, name: name.isEmpty ? "iPod" : name, model: model)
            }
        }
        return nil
    }
}
