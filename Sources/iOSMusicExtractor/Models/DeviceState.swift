import Foundation

struct ConnectedDevice: Equatable {
    let id: String
    let name: String
    let model: String?
}

enum DeviceConnectionState: Equatable {
    case searching
    case disconnected
    case connected(ConnectedDevice)
    case unreadable(String)

    var statusLine: String {
        switch self {
        case .searching:
            return "No device connected"
        case .disconnected:
            return "No device connected"
        case .connected(let device):
            return "Connected: \(device.name)"
        case .unreadable(let message):
            return message.isEmpty ? "No device connected" : "Device connected"
        }
    }
}
