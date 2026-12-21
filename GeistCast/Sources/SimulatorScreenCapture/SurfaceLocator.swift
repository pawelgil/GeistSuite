internal import CoreSimulatorPrivate
import Foundation
import IOSurface

enum SurfaceLocator {
    static func screens(of device: SimDevice) -> [UInt32: any SimScreen] {
        guard let io = device.io else { return [:] }
        let selector = NSSelectorFromString("descriptor")
        var screens: [UInt32: any SimScreen] = [:]
        for case let port as NSObject in io.ioPorts {
            guard port.responds(to: selector),
                  let screen = port.perform(selector)?.takeUnretainedValue() as? SimScreen,
                  let id = screen.screenProperties?.screenID else { continue }
            screens[id] = screen
        }
        return screens
    }

    static func surface(of screen: any SimScreen) -> IOSurface? {
        let selector = NSSelectorFromString("framebufferSurface")
        guard let object = screen as? NSObject, object.responds(to: selector) else { return nil }
        return object.perform(selector)?.takeUnretainedValue() as? IOSurface
    }
}
