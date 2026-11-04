import AudioToolbox
import Foundation
import GeistCameraShimCore
import Testing

struct AudioRuntimePreparationTests {
    @Test func prepare_OutputCallbacksArrive_ClosesTheTemporaryOutput() {
        let sut = GeistAudioRuntimePreparation()
        let output = OutputRuntimeFake()

        let result = sut.prepare(withOutputPermitted: true) { output }

        #expect(result == noErr)
        #expect(output.state == .closed)
    }

    @Test func prepare_PreviouslyReady_DoesNotCreateAnotherOutput() {
        let sut = GeistAudioRuntimePreparation()
        #expect(sut.prepare(withOutputPermitted: true) { OutputRuntimeFake() } == noErr)

        let result = sut.prepare(withOutputPermitted: true) {
            Issue.record("Ready runtime must not create another output")
            return nil
        }

        #expect(result == noErr)
    }

    @Test func prepare_InputOnly_DoesNotStartOutputOrCacheReadiness() {
        let sut = GeistAudioRuntimePreparation()
        #expect(sut.prepare(withOutputPermitted: false) {
            Issue.record("Input-only session must not create output")
            return nil
        } == noErr)
        let output = OutputRuntimeFake()

        #expect(sut.prepare(withOutputPermitted: true) { output } == noErr)
        #expect(output.state == .closed)
    }

    @Test func prepare_NoOutput_CanRecoverOnALaterCall() {
        let sut = GeistAudioRuntimePreparation()

        #expect(sut.prepare(withOutputPermitted: true) { nil } == kAudio_MemFullError)
        #expect(sut.prepare(withOutputPermitted: true) { OutputRuntimeFake() } == noErr)
    }

    @Test func prepare_ConcurrentCallers_ShareOneOutput() {
        let usage = exerciseConcurrentPreparation(ready: true)

        #expect(usage.attempts == 1)
        #expect(usage.peakActive == 1)
    }

    @Test func prepare_ConcurrentFailures_NeverOverlapNativeOutputs() {
        let usage = exerciseConcurrentPreparation(ready: false)

        #expect(usage.attempts > 0)
        #expect(usage.peakActive == 1)
    }

    @Test(arguments: [OutputRuntimeFake.Availability.disposalRejected, .silentDisposalRejected])
    private func prepare_DisposalFails_DoesNotAccumulateTemporaryUnits(availability: OutputRuntimeFake.Availability) {
        let sut = GeistAudioRuntimePreparation()
        let output = OutputRuntimeFake(availability: availability)
        let failure = sut.prepare(withOutputPermitted: true) { output }
        #expect(failure != noErr)
        #expect(output.state == .disposalFailed)

        #expect(sut.prepare(withOutputPermitted: true) {
            Issue.record("A failed disposal must not create another temporary unit")
            return nil
        } == failure)
    }

    private func exerciseConcurrentPreparation(ready: Bool) -> (attempts: Int, peakActive: Int) {
        let runtime = ConcurrentRuntime()
        let backend = ControlledOutputRuntime()
        let controller = DispatchGroup()
        controller.enter()
        // Native preparation blocks synchronously; a separate controller releases its callbacks.
        DispatchQueue.global().async { backend.releaseAttempts(); controller.leave() }
        DispatchQueue.concurrentPerform(iterations: 16) { _ in
            let result = runtime.value.prepare(withOutputPermitted: true) { ControlledOutput(runtime: backend, ready: ready) }
            #expect(result == (ready ? noErr : kAudioUnitErr_CannotDoInCurrentContext))
        }
        backend.finish()
        #expect(controller.wait(timeout: .now() + 2) == .success)
        return backend.usage
    }

    @Test(arguments: [OutputRuntimeFake.Availability.startRejected, .silent])
    private func prepare_OutputFails_AllowsALaterCallerToTry(availability: OutputRuntimeFake.Availability) {
        let sut = GeistAudioRuntimePreparation()
        let output = OutputRuntimeFake(availability: availability)
        #expect(sut.prepare(withOutputPermitted: true) { output } != noErr)
        #expect(output.state == .closed || output.state == .disposalFailed)

        #expect(sut.prepare(withOutputPermitted: true) { OutputRuntimeFake() } == noErr)
    }
}

/// The lock protects attempt accounting; semaphores hand off pending outputs to the controller.
private final class ControlledOutputRuntime: @unchecked Sendable {
    // MARK: Properties

    private let lock = NSLock()
    private let pending = DispatchSemaphore(value: 0)
    private var outputs: [ControlledOutput] = []
    private var active = 0
    private var peak = 0
    private var attempts = 0

    // MARK: Computed Properties

    var usage: (attempts: Int, peakActive: Int) {
        lock.withLock { (attempts, peak) }
    }

    // MARK: Functions

    func begin(_ output: ControlledOutput) {
        lock.withLock {
            active += 1
            attempts += 1
            peak = max(peak, active)
            outputs.append(output)
        }
        pending.signal()
    }

    func close() {
        lock.withLock { active -= 1 }
    }

    func releaseAttempts() {
        while true {
            pending.wait()
            guard let output = lock.withLock({ outputs.isEmpty ? nil : outputs.removeFirst() }) else { return }
            output.callback.signal()
        }
    }

    func finish() {
        pending.signal()
    }
}

/// All shared mutation belongs to the locked runtime; the callback handoff uses a semaphore.
private final class ControlledOutput: NSObject, GeistAudioPreparationOutput, @unchecked Sendable {
    // MARK: Properties

    let callback = DispatchSemaphore(value: 0)

    private let runtime: ControlledOutputRuntime
    private let ready: Bool

    // MARK: Lifecycle

    init(runtime: ControlledOutputRuntime, ready: Bool) {
        self.runtime = runtime
        self.ready = ready
    }

    // MARK: Functions

    func start() -> OSStatus {
        runtime.begin(self); return noErr
    }

    func awaitReadiness() -> Bool {
        callback.wait(); return ready
    }

    func close() -> OSStatus {
        runtime.close(); return noErr
    }
}

/// The native coordinator protects its state with NSCondition.
private final class ConcurrentRuntime: @unchecked Sendable {
    let value = GeistAudioRuntimePreparation()
}

private final class OutputRuntimeFake: NSObject, GeistAudioPreparationOutput {
    // MARK: Nested Types

    enum Availability { case working, startRejected, silent, disposalRejected, silentDisposalRejected }
    enum State { case idle, running, startFailed, callbackObserved, closed, disposalFailed }

    // MARK: Properties

    private(set) var state = State.idle

    private let availability: Availability

    // MARK: Lifecycle

    init(availability: Availability = .working) {
        self.availability = availability
    }

    // MARK: Functions

    func start() -> OSStatus {
        #expect(state == .idle)
        state = availability == .startRejected ? .startFailed : .running
        return state == .startFailed ? kAudioUnitErr_FailedInitialization : noErr
    }

    func awaitReadiness() -> Bool {
        #expect(state == .running)
        if availability == .silent || availability == .silentDisposalRejected { return false }
        state = .callbackObserved
        return true
    }

    func close() -> OSStatus {
        #expect(state == .running || state == .startFailed || state == .callbackObserved)
        state = availability == .disposalRejected || availability == .silentDisposalRejected ? .disposalFailed : .closed
        return state == .disposalFailed ? kAudioUnitErr_CannotDoInCurrentContext : noErr
    }
}
