import CoreVideo
import Foundation
import os
import VideoToolbox

final class DuoBroadcastVideo: Sendable {
    private struct Converter {
        let session: VTPixelTransferSession
        let pool: CVPixelBufferPool
        let width: Int
        let height: Int

        init?(width: Int, height: Int) {
            guard width > 0, height > 0 else { return nil }
            self.width = width
            self.height = height
            let outputWidth = min(1080, width) & ~1
            let outputHeight = 2 * ((outputWidth * height + 2 * width - 1) / (2 * width))
            let attributes: [CFString: Any] = [
                kCVPixelBufferWidthKey: outputWidth,
                kCVPixelBufferHeightKey: outputHeight,
                kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
                kCVPixelBufferIOSurfacePropertiesKey: [:] as [String: Any],
            ]
            var session: VTPixelTransferSession?
            var pool: CVPixelBufferPool?
            guard VTPixelTransferSessionCreate(allocator: nil, pixelTransferSessionOut: &session) == noErr,
                  let session,
                  CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &pool) == kCVReturnSuccess,
                  let pool else { return nil }
            self.session = session
            self.pool = pool
        }

        func transfer(_ source: CVPixelBuffer) -> CVPixelBuffer? {
            var output: CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &output) == kCVReturnSuccess, let output,
                  VTPixelTransferSessionTransferImage(session, from: source, to: output) == noErr
            else { return nil }
            return output
        }
    }

    static var orientationKey: CFString { "GeistCast.DuoOrientation" as CFString }
    private let converter = OSAllocatedUnfairLock<Converter?>(uncheckedState: nil)

    func convert(_ source: CVPixelBuffer, interfaceOrientation: UInt32) -> CVPixelBuffer? {
        let width = CVPixelBufferGetWidth(source)
        let height = CVPixelBufferGetHeight(source)
        let result = converter.withLockUnchecked { current in
            if current?.width != width || current?.height != height {
                current = Converter(width: width, height: height)
            }
            return current?.transfer(source)
        }
        guard let result else { return nil }
        let orientation: UInt32 = switch interfaceOrientation {
        case 2: 3
        case 3: 6
        case 4: 8
        default: 1
        }
        CVBufferSetAttachment(result, Self.orientationKey, NSNumber(value: orientation), .shouldNotPropagate)
        return result
    }
}
