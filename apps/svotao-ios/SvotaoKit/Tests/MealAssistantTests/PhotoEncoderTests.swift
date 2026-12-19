import CoreGraphics
import Foundation
import ImageIO
import MealAssistant
import Testing
import UniformTypeIdentifiers

@Suite struct PhotoEncoderTests {
    @Test func longSideIsCappedAt1280() throws {
        let photo = try PhotoEncoder.encode(sourceData(width: 3000, height: 2000, type: .jpeg))
        let size = try dimensions(of: photo.jpeg)
        #expect(size.width == 1280)
        #expect(size.height == 853)
    }

    @Test func outputIsJPEG() throws {
        let photo = try PhotoEncoder.encode(sourceData(width: 800, height: 600, type: .png))
        #expect(photo.jpeg.prefix(3) == Data([0xFF, 0xD8, 0xFF]))
        #expect(imageType(of: photo.jpeg) == UTType.jpeg.identifier)
    }

    @Test func locationCameraAndTIFFMetadataAreStripped() throws {
        let photo = try PhotoEncoder.encode(sourceData(width: 3000, height: 2000, type: .jpeg))
        let properties = try metadata(of: photo.jpeg)
        #expect(properties[gpsKey] == nil)
        #expect(properties[tiffKey] == nil)
        let exif = properties[exifKey] as? [String: Any] ?? [:]
        #expect(exif[kCGImagePropertyExifUserComment as String] == nil)
        #expect(exif[kCGImagePropertyExifDateTimeOriginal as String] == nil)
    }

    @Test func orientationIsAppliedToThePixels() throws {
        let rotated = sourceData(width: 3000, height: 2000, type: .jpeg, orientation: 6)
        let photo = try PhotoEncoder.encode(rotated)
        let size = try dimensions(of: photo.jpeg)
        #expect(size.height == 1280)
        #expect(size.width == 853)
    }

    @Test func smallImageIsNotUpscaled() throws {
        let photo = try PhotoEncoder.encode(sourceData(width: 400, height: 300, type: .jpeg))
        let size = try dimensions(of: photo.jpeg)
        #expect(size.width == 400)
        #expect(size.height == 300)
    }

    @Test func pngInputYieldsJPEG() throws {
        let photo = try PhotoEncoder.encode(sourceData(width: 2000, height: 1000, type: .png))
        #expect(imageType(of: photo.jpeg) == UTType.jpeg.identifier)
        #expect(try dimensions(of: photo.jpeg).width == 1280)
    }

    @Test(.enabled(if: heicEncodingIsAvailable))
    func heicInputYieldsJPEG() throws {
        let photo = try PhotoEncoder.encode(sourceData(width: 2000, height: 1000, type: .heic))
        #expect(imageType(of: photo.jpeg) == UTType.jpeg.identifier)
        #expect(try dimensions(of: photo.jpeg).width == 1280)
    }

    @Test func noisyLargePhotoStaysWithinOneMegabyte() throws {
        let photo = try PhotoEncoder.encode(noisySourceData(width: 3000, height: 2000))
        #expect(photo.jpeg.count <= 1_000_000)
        #expect(imageType(of: photo.jpeg) == UTType.jpeg.identifier)
    }

    @Test func unreadableInputIsRejected() {
        #expect(throws: PhotoEncodingError.unreadable) {
            try PhotoEncoder.encode(Data([1, 2, 3, 4]))
        }
    }
}

private let gpsKey = "{GPS}"
private let exifKey = "{Exif}"
private let tiffKey = "{TIFF}"

private let heicEncodingIsAvailable: Bool = {
    let output = NSMutableData()
    return CGImageDestinationCreateWithData(output, UTType.heic.identifier as CFString, 1, nil) != nil
}()

private func sourceData(width: Int, height: Int, type: UTType, orientation: Int? = nil) -> Data {
    let image = makeImage(width: width, height: height) { x, y in
        (UInt8(x * 255 / width), UInt8(y * 255 / height), UInt8((x + y) % 256))
    }
    return encodeSource(image, type: type, orientation: orientation)
}

private func noisySourceData(width: Int, height: Int) -> Data {
    var generator = SystemRandomNumberGenerator()
    let image = makeImage(width: width, height: height) { _, _ in
        (UInt8.random(in: 0...255, using: &generator),
         UInt8.random(in: 0...255, using: &generator),
         UInt8.random(in: 0...255, using: &generator))
    }
    return encodeSource(image, type: .jpeg, orientation: nil)
}

private func makeImage(
    width: Int, height: Int, pixel: (Int, Int) -> (UInt8, UInt8, UInt8)
) -> CGImage {
    var bytes = [UInt8](repeating: 255, count: width * height * 4)
    for y in 0..<height {
        for x in 0..<width {
            let offset = (y * width + x) * 4
            let (red, green, blue) = pixel(x, y)
            bytes[offset] = red
            bytes[offset + 1] = green
            bytes[offset + 2] = blue
        }
    }
    let provider = CGDataProvider(data: Data(bytes) as CFData)!
    return CGImage(
        width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
        bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
        provider: provider, decode: nil, shouldInterpolate: false,
        intent: .defaultIntent
    )!
}

private func encodeSource(_ image: CGImage, type: UTType, orientation: Int?) -> Data {
    let output = NSMutableData()
    let destination = CGImageDestinationCreateWithData(output, type.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, sourceProperties(orientation: orientation) as CFDictionary)
    CGImageDestinationFinalize(destination)
    return output as Data
}

private func sourceProperties(orientation: Int?) -> [CFString: Any] {
    var properties: [CFString: Any] = [
        kCGImagePropertyGPSDictionary: [
            kCGImagePropertyGPSLatitude: 48.8566,
            kCGImagePropertyGPSLatitudeRef: "N",
            kCGImagePropertyGPSLongitude: 2.3522,
            kCGImagePropertyGPSLongitudeRef: "E",
        ],
        kCGImagePropertyExifDictionary: [
            kCGImagePropertyExifUserComment: "private",
        ],
        kCGImagePropertyTIFFDictionary: [
            kCGImagePropertyTIFFMake: "TestCam",
            kCGImagePropertyTIFFModel: "Model X",
        ],
    ]
    if let orientation {
        properties[kCGImagePropertyOrientation] = orientation
    }
    return properties
}

private func metadata(of jpeg: Data) throws -> [String: Any] {
    let source = try imageSource(jpeg)
    let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any]
    return properties ?? [:]
}

private func dimensions(of jpeg: Data) throws -> (width: Int, height: Int) {
    let properties = try metadata(of: jpeg)
    let width = properties[kCGImagePropertyPixelWidth as String] as? Int
    let height = properties[kCGImagePropertyPixelHeight as String] as? Int
    return (try #require(width), try #require(height))
}

private func imageType(of jpeg: Data) -> String? {
    guard let source = try? imageSource(jpeg) else { return nil }
    return CGImageSourceGetType(source) as String?
}

private func imageSource(_ data: Data) throws -> CGImageSource {
    try #require(CGImageSourceCreateWithData(data as CFData, nil))
}
