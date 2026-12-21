import CoreMedia
import CoreVideo
import Foundation
import SimulatorScreenCapture

final class SimulatorScreenBroadcastSource: BroadcastSource {
    private let capture: SimulatorScreenCapture
    private let onDisplayChange: @Sendable () -> Void

    init(udid: UUID, simctlSetPath: String?, onDisplayChange: @escaping @Sendable () -> Void) throws {
        self.onDisplayChange = onDisplayChange
        self.capture = try SimulatorScreenCapture(udid: udid, setPath: simctlSetPath)
    }

    func start(into sink: any BroadcastSink) throws {
        try capture.start(deliveringTo: { frame in
            sink.sendVideo(frame.pixelBuffer)
        }, onDisplayChange: onDisplayChange)
    }

    func stop() {
        capture.stop()
    }
}
