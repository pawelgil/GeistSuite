import CoreVideo
import Foundation
import Testing
@testable import GeistBroadcast

struct DuoBroadcastVideoTests {
    @Test
    func convert_PanelChanges_ProducesFullRangeReplayKitFrames() throws {
        let converter = DuoBroadcastVideo()
        for (width, height, outputHeight) in [(1398, 2034, 1572), (1878, 2670, 1536), (2007, 2853, 1536)] {
            let frame = try pixelBuffer(width, height)
            let output = try #require(converter.convert(frame, interfaceOrientation: 1))
            #expect(CVPixelBufferGetWidth(output) == 1080)
            #expect(CVPixelBufferGetHeight(output) == outputHeight)
            #expect(CVPixelBufferGetPixelFormatType(output) == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange)
            #expect(CVPixelBufferGetPlaneCount(output) == 2)
        }
    }

    @Test
    func sendVideo_InterfaceRotation_PreservesOrientationThroughWire() throws {
        let converter = DuoBroadcastVideo()
        let input = try pixelBuffer(128, 192)
        for (interface, expected): (UInt32, UInt32) in [(1, 1), (2, 3), (3, 6), (4, 8), (0, 1)] {
            let converted = try #require(converter.convert(input, interfaceOrientation: interface))
            let header = try send(converted)
            #expect(header.videoOrientation == expected)
            #expect(header.pixelFormatFourCC == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange)
            #expect(header.payloadSize == 192 * header.bytesPerRowPlane0 + 96 * header.bytesPerRowPlane1)
        }
    }

    @Test
    func sendVideo_UnconvertedInput_PreservesOriginalFormat() throws {
        let header = try send(pixelBuffer(128, 192))
        #expect(header.videoOrientation == 0)
        #expect(header.pixelFormatFourCC == kCVPixelFormatType_32BGRA)
    }

    private func send(_ frame: CVPixelBuffer) throws -> FrameHeader {
        let queue = BoundedFrameQueue<Data>(capacity: 1)
        SessionBroadcastSink(videoQueue: queue, micQueue: .init(capacity: 1)).sendVideo(frame)
        guard case let .received(bytes) = queue.dequeue(timeoutSeconds: 0) else { throw Failure.missingFrame }
        return try #require(FrameHeader.decoded(from: bytes))
    }

    private func pixelBuffer(_ width: Int, _ height: Int) throws -> CVPixelBuffer {
        var buffer: CVPixelBuffer?
        let attributes = [kCVPixelBufferIOSurfacePropertiesKey: [:] as [String: Any]] as CFDictionary
        let status = CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, attributes, &buffer)
        try #require(status == kCVReturnSuccess)
        return try #require(buffer)
    }

    private enum Failure: Error { case missingFrame }
}
