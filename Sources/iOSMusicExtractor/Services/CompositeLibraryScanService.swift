import Foundation

final class CompositeLibraryScanService: LibraryScanService {
    private let services: [LibraryScanService]

    init(services: [LibraryScanService]) {
        self.services = services
    }

    func scan(device: ConnectedDevice?) async throws -> [TrackMetadata] {
        var firstError: Error?

        for service in services {
            do {
                let tracks = try await service.scan(device: device)
                if !tracks.isEmpty {
                    return tracks
                }
            } catch {
                if firstError == nil {
                    firstError = error
                }
            }
        }

        if let firstError {
            throw firstError
        }

        return []
    }
}
