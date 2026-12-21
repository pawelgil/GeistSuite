internal import CoreSimulatorPrivate
import Foundation
import IOSurface
import Synchronization

enum SimulatorScreenError: Error {
    case screenCallbacksUnavailable
    case displayUnavailable
    case noIOSurface
    case deviceNotFound(UUID)
    case frameworkUnavailable
    case serviceContextFailed(any Error)
    case deviceSetFailed(any Error)
}

// The screen registration is immutable. Only one caller can invalidate it.
final class ScreenCallbackRegistrar: @unchecked Sendable {
    private let screen: any SimScreen
    private let callbackUUID = UUID()
    private let invalidated = Mutex(false)
    private let monitor: DisplayMonitor?
    private let orientation = Mutex<UInt32>(1)
    private let emitter: FrameEmitter

    init(device: SimDevice, queue: DispatchQueue, finish: @escaping @Sendable () -> Void) throws {
        let screens = SurfaceLocator.screens(of: device)
        let builtIn = Set(screens.keys.filter { screens[$0]?.screenProperties?.screenType == 0 })
        let monitor = builtIn.count > 1
            ? try DisplayMonitor(device: device, builtIn: builtIn, finish: finish)
            : nil
        let screenID = monitor.map { $0.screenID } ?? (builtIn.first ?? 1)
        guard let screenID, let screen = screens[screenID] else {
            throw SimulatorScreenError.screenCallbacksUnavailable
        }
        guard let surface = SurfaceLocator.surface(of: screen) else {
            if monitor != nil { finish() }
            throw SimulatorScreenError.noIOSurface
        }
        self.screen = screen
        self.monitor = monitor
        let emitter = FrameEmitter(surface: surface)
        self.emitter = emitter
        orientation.withLock { $0 = screen.screenProperties?.uiOrientation ?? 1 }
        screen.registerCallbacks(
            with: callbackUUID,
            callbackQueue: queue,
            frameCallback: { emitter.notifyFrame() },
            surfacesChangedCallback: { unmask, masked in
                if let surface = unmask ?? masked { emitter.replaceSurface(surface) }
            },
            propertiesChangedCallback: { [weak self] properties in
                self?.orientation.withLock { $0 = properties.uiOrientation }
            }
        )
        // A surface swap can occur between lookup and callback registration.
        if let latest = SurfaceLocator.surface(of: screen) { emitter.replaceSurface(latest) }
    }

    func start(_ handler: @escaping SimulatorScreenCapture.FrameHandler) {
        emitter.start { [weak self] frame in
            guard let self, !invalidated.withLock({ $0 }) else { return }
            var frame = frame
            if let monitor {
                guard monitor.screenID != nil else { return }
                frame.duoInterfaceOrientation = orientation.withLock { $0 }
            }
            handler(frame)
        }
    }

    deinit { invalidate() }

    func invalidate() {
        let shouldUnregister = invalidated.withLock { flag in
            guard !flag else { return false }
            flag = true
            return true
        }
        guard shouldUnregister else { return }
        screen.unregisterScreenCallbacks(with: callbackUUID)
        emitter.stop()
    }
}
