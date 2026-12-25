import Foundation
import Network
import Observation

/// What iOS says about the network. A server that is down does not show here.
@MainActor
@Observable
final class Connection {
    private(set) var isOnline = true
    /// Mobile data, a hotspot or Low Data Mode.
    private(set) var isLimited = false
    private let monitor = NWPathMonitor()

    #if DEBUG
        /// The launch argument "-offline YES".
        nonisolated static var isSwitchedOff: Bool { UserDefaults.standard.bool(forKey: "offline") }
    #else
        nonisolated static let isSwitchedOff = false
    #endif

    func start() {
        #if DEBUG
            // For checks in the simulator, which has the Mac's network.
            if Self.isSwitchedOff { return update(isOnline: false, isLimited: false) }
        #endif
        monitor.pathUpdateHandler = { [weak self] path in
            let isOnline = path.status == .satisfied
            let isLimited = path.isExpensive || path.isConstrained
            MainActor.assumeIsolated { self?.update(isOnline: isOnline, isLimited: isLimited) }
        }
        monitor.start(queue: .main)
    }

    func update(isOnline: Bool, isLimited: Bool) {
        if self.isOnline != isOnline { self.isOnline = isOnline }
        if self.isLimited != isLimited { self.isLimited = isLimited }
    }
}
