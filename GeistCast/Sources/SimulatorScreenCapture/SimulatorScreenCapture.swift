internal import CoreSimulatorPrivate
import Foundation
import GeistKit
import IOSurface
import Synchronization

/// @unchecked Sendable: `device` is an ObjC `SimDevice` (not formally
/// Sendable) but is `let`-immutable post-init; `registrar` is protected
/// by `Mutex`.
public final class SimulatorScreenCapture: @unchecked Sendable {
    public typealias FrameHandler = @Sendable (ScreenFrame) -> Void

    private let device: SimDevice
    private let registrarQueue = DispatchQueue(label: "geistcast.simulator-capture.callbacks", qos: .userInteractive)
    private let registrar = Mutex<ScreenCallbackRegistrar?>(nil)

    /// `setPath` is the CoreSimulator device set (e.g. a noggenfogger
    /// session sandbox); `nil` uses the Xcode default set.
    public init(udid: UUID,
                setPath: String? = nil,
                developerDirResolver: any DeveloperDirResolving = LiveDeveloperDirResolver()) throws {
        guard NSClassFromString("SimServiceContext") != nil else {
            throw SimulatorScreenError.frameworkUnavailable
        }
        guard let developerDir = developerDirResolver.resolve() else {
            throw SimulatorScreenError.frameworkUnavailable
        }
        let context: SimServiceContext
        do {
            context = try SimServiceContext.sharedServiceContext(forDeveloperDir: developerDir)
        } catch {
            throw SimulatorScreenError.serviceContextFailed(error)
        }
        let deviceSet: SimDeviceSet
        do {
            if let setPath { deviceSet = try context.deviceSet(withPath: setPath) }
            else { deviceSet = try context.defaultDeviceSet() }
        } catch {
            throw SimulatorScreenError.deviceSetFailed(error)
        }
        guard let resolved = deviceSet.devicesByUDID?[udid] else {
            throw SimulatorScreenError.deviceNotFound(udid)
        }
        self.device = resolved
    }

    /// Replaces any prior handler.
    public func start(deliveringTo handler: @escaping FrameHandler) throws {
        try start(deliveringTo: handler, onInvalidation: { _ in })
    }

    package func start(deliveringTo handler: @escaping FrameHandler,
                       onInvalidation: @escaping @Sendable (DisplayInvalidation) -> Void) throws {
        let fresh = try ScreenCallbackRegistrar(device: device, queue: registrarQueue, onInvalidation: onInvalidation)
        let previous = registrar.withLock { current in
            let old = current
            current = fresh
            return old
        }
        previous?.invalidate()
        fresh.start(handler)
    }

    /// Synchronous + idempotent.
    public func stop() {
        let previous = registrar.withLock { current -> ScreenCallbackRegistrar? in
            let r = current
            current = nil
            return r
        }
        previous?.invalidate()
    }

    deinit {
        stop()
    }
}
