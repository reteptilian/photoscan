import Foundation
import ImageIO
import UniformTypeIdentifiers
import CoreGraphics

@main
struct CaptureSetupSmoke {
    static func main() throws {
        // Uncalibrated lock-only scanning is no longer the default.
        var setup = CaptureSetup(hasArchive: true, connected: true, supportsSettings: true,
            supportsCalibration: true, supportsLightMatching: true, hasSettings: true, locked: true)
        precondition(setup.step == .lights)
        setup.lightsMatched = true
        precondition(setup.step == .gray)
        setup.hasGray = true
        precondition(setup.step == .flat && !setup.status.contains("Next: capture gray"))
        setup.hasFlat = true
        precondition(setup.step == .ready)
        // Settings/session invalidation must require matching even when references exist.
        setup.lightsMatched = false
        precondition(setup.step == .lights)
        setup.withoutCalibration = true
        precondition(setup.step == .ready)
        setup.locked = false
        precondition(setup.step == .lock)
        setup.connected = false
        precondition(setup.step == .camera)
        setup.hasArchive = false
        precondition(setup.step == .archive)
        setup.hasArchive = true; setup.connected = true; setup.supportsLightMatching = false
        setup.withoutCalibration = false
        precondition(setup.step == .unsupported)
        setup.withoutCalibration = true
        precondition(setup.step == .lock, "Testing can use a camera without light matching")
        setup.hasSettings = false
        precondition(setup.step == .waitingForSettings)
        // All prerequisite combinations: ready only when every required condition holds.
        for bits in 0..<256 {
            func flag(_ index: Int) -> Bool { bits & (1 << index) != 0 }
            let state = CaptureSetup(hasArchive: flag(0), connected: flag(1), supportsSettings: true,
                supportsCalibration: true, supportsLightMatching: true, hasSettings: flag(2),
                locked: flag(3), lightsMatched: flag(4), hasGray: flag(5), hasFlat: flag(6),
                withoutCalibration: flag(7))
            let expected = flag(0) && flag(1) && flag(2) && flag(3)
                && (flag(7) || (flag(4) && flag(5) && flag(6)))
            precondition((state.step == .ready) == expected)
        }
        // Full-resolution chart becomes a bounded, orientation-correct display image.
        let context = CGContext(data: nil, width: 4000, height: 2000, bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(CGColor(gray: 0.5, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 4000, height: 2000))
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, [kCGImagePropertyOrientation: 6] as CFDictionary)
        precondition(CGImageDestinationFinalize(destination))
        let preview = try GrayChartPreview.make(data as Data)
        precondition(preview.width == 800 && preview.height == 1600)
        let original = CGImageSourceCreateWithData(data, nil)!
        let properties = CGImageSourceCopyPropertiesAtIndex(original, 0, nil)! as NSDictionary
        precondition(properties[kCGImagePropertyPixelWidth] as? Int == 4000)
        do { _ = try GrayChartPreview.make(Data()); fatalError("Accepted corrupt chart") } catch {}
        print("Capture prerequisites, testing bypass, and oriented chart preview passed")
    }
}
