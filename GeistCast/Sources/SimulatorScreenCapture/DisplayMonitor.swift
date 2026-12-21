internal import CoreSimulatorPrivate
import Foundation
import Synchronization

// The subscription is immutable after setup. Its serial XPC callbacks access only mutex-protected state.
final class DisplayMonitor: @unchecked Sendable {
    private let selection: Mutex<DisplaySelection>
    private let ready = DispatchSemaphore(value: 0)
    private let finish: @Sendable () -> Void
    private var subscription: GeistDisplaySubscription?

    init(device: SimDevice, builtIn: Set<UInt32>, finish: @escaping @Sendable () -> Void) throws {
        self.finish = finish
        selection = Mutex(DisplaySelection(builtIn: builtIn))
        subscription = GeistDisplaySubscription(device: device) { [weak self] ids in
            self?.receive(ids?.map(\.uint32Value))
        }
        // Capture starts synchronously. The subscription delivers its initial snapshot on a dedicated queue.
        guard subscription != nil, ready.wait(timeout: .now() + 2) == .success, screenID != nil else {
            receive(nil)
            throw SimulatorScreenError.displayUnavailable
        }
    }

    var screenID: UInt32? {
        selection.withLock { $0.ended ? nil : $0.screenID }
    }

    private func receive(_ ids: [UInt32]?) {
        let event = selection.withLock { $0.receive(ids) }
        switch event {
        case .selected: ready.signal()
        case .finish:
            ready.signal()
            finish()
        case .unchanged: break
        }
    }
}
