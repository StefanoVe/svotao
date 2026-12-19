import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum PhotoEncodingError: Error, Equatable, Sendable {
    case unreadable
    case tooLarge
}

public enum PhotoEncoder {
    static let byteLimit = 1_000_000

    static let steps: [(longSide: Int, quality: Double)] = [
        (1280, 0.7),
        (1280, 0.5),
        (1280, 0.35),
        (1024, 0.5),
    ]

    public static func encode(_ source: Data) throws -> EncodedPhoto {
        guard let imageSource = CGImageSourceCreateWithData(source as CFData, nil),
              let sourceLongSide = longSide(of: imageSource)
        else {
            throw PhotoEncodingError.unreadable
        }
        for step in steps {
            let maxSide = min(step.longSide, sourceLongSide)
            guard let image = thumbnail(of: imageSource, maxSide: maxSide),
                  let jpeg = jpegData(from: image, quality: step.quality)
            else {
                throw PhotoEncodingError.unreadable
            }
            if jpeg.count <= byteLimit {
                return EncodedPhoto(jpeg: jpeg)
            }
        }
        throw PhotoEncodingError.tooLarge
    }

    private static func longSide(of imageSource: CGImageSource) -> Int? {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(imageSource, 0, nil) as? [String: Any],
              let width = properties[kCGImagePropertyPixelWidth as String] as? Int,
              let height = properties[kCGImagePropertyPixelHeight as String] as? Int
        else {
            return nil
        }
        return max(width, height)
    }

    private static func thumbnail(of imageSource: CGImageSource, maxSide: Int) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxSide,
        ]
        return CGImageSourceCreateThumbnailAtIndex(imageSource, 0, options as CFDictionary)
    }

    private static func jpegData(from image: CGImage, quality: Double) -> Data? {
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            output, UTType.jpeg.identifier as CFString, 1, nil
        ) else {
            return nil
        }
        let options: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        CGImageDestinationAddImage(destination, image, options as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            return nil
        }
        return output as Data
    }
}
