import CoreMedia
import CoreVideo
import GeistBroadcastShimCore
import Foundation
import Testing
@testable import GeistBroadcast

struct DuoBroadcastVideoTests {
    @Test
    func convert_PanelChanges_ProducesFullRangeReplayKitFrames() throws {
        let converter = DuoBroadcastVideo()
        for (width, height, outputHeight) in [(1398, 2034, 1572), (1878, 2670, 1536), (2007, 2853, 1536)] {
            let frame = try pixelBuffer(width, height)
            let output = try #require(converter.convert(frame, interfaceOrientation: 1)).pixelBuffer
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
        let header = try send(BroadcastVideoFrame(pixelBuffer: pixelBuffer(128, 192), orientation: nil))
        #expect(header.videoOrientation == 0)
        #expect(header.pixelFormatFourCC == kCVPixelFormatType_32BGRA)
    }

    @Test
    func createVideoSample_DuoFrame_AttachesNonPropagatingOrientation() throws {
        let input = try pixelBuffer(128, 192)
        let pts = CMTime(value: 12, timescale: 5)
        let key = "orientation" as CFString
        let sample = try #require(GC_CreateVideoSample(input, pts, 8, key))
        var mode = kCMAttachmentMode_ShouldPropagate
        let value = CMGetAttachment(sample, key: key, attachmentModeOut: &mode) as? NSNumber
        #expect(value?.uint32Value == 8)
        #expect(mode == kCMAttachmentMode_ShouldNotPropagate)
        #expect(!sample.duration.isValid)
        #expect(sample.presentationTimeStamp == pts)
        #expect(CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) == nil)
    }

    @Test
    func createVideoSample_OrdinaryVideo_KeepsLegacyTimingAndDisplayFlag() throws {
        let input = try pixelBuffer(128, 192)
        let key = "orientation" as CFString
        let sample = try #require(GC_CreateVideoSample(input, .zero, 0, key))
        #expect(CMGetAttachment(sample, key: key, attachmentModeOut: nil) == nil)
        #expect(sample.duration == CMTime(value: 1, timescale: 30))
        let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[String: Bool]]
        #expect(attachments?.first?[kCMSampleAttachmentKey_DisplayImmediately as String] == true)
    }

    private func send(_ frame: BroadcastVideoFrame) throws -> FrameHeader {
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
