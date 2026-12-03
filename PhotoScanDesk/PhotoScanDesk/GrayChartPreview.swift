import Foundation
import ImageIO
import CoreGraphics

/// Decode once at display resolution. Measurement always uses the original capture data.
enum GrayChartPreview {
    static func make(_ data: Data) throws -> CGImage {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1600,
                kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return image
    }
}
