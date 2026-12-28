import Foundation
import Network
import Observation

/// Whether the phone is online, so a map without land can say why.
@MainActor @Observable final class Connection {
    private(set) var isOnline = true
    @ObservationIgnored private let monitor = NWPathMonitor()

    init() {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "mbOffline") { isOnline = false; return }
        #endif
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            Task { @MainActor in self?.isOnline = online }
        }
        monitor.start(queue: .global(qos: .utility))
    }
}
