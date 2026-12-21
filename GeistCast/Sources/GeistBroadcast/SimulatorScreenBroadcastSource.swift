import CoreMedia
import CoreVideo
import Foundation
import SimulatorScreenCapture

final class SimulatorScreenBroadcastSource: BroadcastSource {
    private let capture: SimulatorScreenCapture
    private let onInvalidation: @Sendable (DisplayInvalidation) -> Void

    init(udid: UUID, simctlSetPath: String?, onInvalidation: @escaping @Sendable (DisplayInvalidation) -> Void) throws {
        self.onInvalidation = onInvalidation
        self.capture = try SimulatorScreenCapture(udid: udid, setPath: simctlSetPath)
    }

    func start(into sink: any BroadcastSink) throws {
        let video = DuoBroadcastVideo()
        try capture.start(deliveringTo: { frame in
            guard let orientation = frame.duoInterfaceOrientation else {
                sink.sendVideo(frame.pixelBuffer)
                return
            }
            if let converted = video.convert(frame.pixelBuffer, interfaceOrientation: orientation) {
                sink.sendVideo(converted)
            }
        }, onInvalidation: onInvalidation)
    }

    func stop() {
        capture.stop()
    }
}
