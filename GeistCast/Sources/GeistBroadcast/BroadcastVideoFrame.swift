import CoreVideo
import ImageIO

struct BroadcastVideoFrame {
    let pixelBuffer: CVPixelBuffer
    let orientation: CGImagePropertyOrientation?
}
