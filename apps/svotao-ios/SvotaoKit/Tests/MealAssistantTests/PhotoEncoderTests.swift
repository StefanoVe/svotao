import CoreGraphics
import Foundation
import ImageIO
import MealAssistant
import Testing
import UniformTypeIdentifiers

typealias PhotoSizeInput = (type: UTType, width: Int, height: Int, orientation: Int?, expectedWidth: Int, expectedHeight: Int)

private let photoSizeRows: [Row<PhotoSizeInput>] = [
    Row("long side is capped at 1280", (.jpeg, 3000, 2000, nil, 1280, 853)),
    Row("orientation is applied to the pixels", (.jpeg, 3000, 2000, 6, 853, 1280)),
    Row("small image is not upscaled", (.jpeg, 400, 300, nil, 400, 300)),
    Row("PNG input yields a capped JPEG", (.png, 2000, 1000, nil, 1280, 640)),
]

private let gpsKey = "{GPS}"
private let exifKey = "{Exif}"
private let tiffKey = "{TIFF}"

private let heicEncodingIsAvailable: Bool = {
    CGImageDestinationCreateWithData(NSMutableData(), UTType.heic.identifier as CFString, 1, nil) != nil
}()

@Suite struct PhotoEncoderTests {
    @Test(arguments: photoSizeRows)
    func encodedPhotoIsJPEGWithCappedAndOrientedPixels(_ row: Row<PhotoSizeInput>) throws {
        let source = sourceData(width: row.value.width, height: row.value.height, type: row.value.type, orientation: row.value.orientation)
        let photo = try PhotoEncoder.encode(source)
        #expect(photo.jpeg.prefix(3) == Data([0xFF, 0xD8, 0xFF]))
        #expect(imageType(of: photo.jpeg) == UTType.jpeg.identifier)
        let size = try dimensions(of: photo.jpeg)
        #expect((size.width, size.height) == (row.value.expectedWidth, row.value.expectedHeight))
    }

    @Test(.enabled(if: heicEncodingIsAvailable))
    func heicInputYieldsJPEG() throws {
        let photo = try PhotoEncoder.encode(sourceData(width: 2000, height: 1000, type: .heic))
        #expect(imageType(of: photo.jpeg) == UTType.jpeg.identifier)
        #expect(try dimensions(of: photo.jpeg).width == 1280)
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

    @Test func noisyPhotoStaysWithinOneMegabyteAndUnreadableInputIsRejected() throws {
        let photo = try PhotoEncoder.encode(sourceData(width: 3000, height: 2000, type: .jpeg, noisy: true))
        #expect(photo.jpeg.count <= 1_000_000)
        #expect(imageType(of: photo.jpeg) == UTType.jpeg.identifier)
        #expect(throws: PhotoEncodingError.unreadable) { try PhotoEncoder.encode(Data([1, 2, 3, 4])) }
    }
}

private func sourceData(width: Int, height: Int, type: UTType, orientation: Int? = nil, noisy: Bool = false) -> Data {
    var generator = SystemRandomNumberGenerator()
    let image = makeImage(width: width, height: height) { x, y in
        if noisy {
            return (UInt8.random(in: 0...255, using: &generator), UInt8.random(in: 0...255, using: &generator), UInt8.random(in: 0...255, using: &generator))
        }
        return (UInt8(x * 255 / width), UInt8(y * 255 / height), UInt8((x + y) % 256))
    }
    return encodeSource(image, type: noisy ? .jpeg : type, orientation: noisy ? nil : orientation)
}

private func makeImage(width: Int, height: Int, pixel: (Int, Int) -> (UInt8, UInt8, UInt8)) -> CGImage {
    var bytes = [UInt8](repeating: 255, count: width * height * 4)
    for y in 0..<height {
        for x in 0..<width {
            let offset = (y * width + x) * 4
            (bytes[offset], bytes[offset + 1], bytes[offset + 2]) = pixel(x, y)
        }
    }
    return CGImage(
        width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
        provider: CGDataProvider(data: Data(bytes) as CFData)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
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
            kCGImagePropertyGPSLatitude: 48.8566, kCGImagePropertyGPSLatitudeRef: "N",
            kCGImagePropertyGPSLongitude: 2.3522, kCGImagePropertyGPSLongitudeRef: "E",
        ],
        kCGImagePropertyExifDictionary: [kCGImagePropertyExifUserComment: "private"],
        kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFMake: "TestCam", kCGImagePropertyTIFFModel: "Model X"],
    ]
    if let orientation {
        properties[kCGImagePropertyOrientation] = orientation
    }
    return properties
}

private func metadata(of jpeg: Data) throws -> [String: Any] {
    (CGImageSourceCopyPropertiesAtIndex(try imageSource(jpeg), 0, nil) as? [String: Any]) ?? [:]
}

private func dimensions(of jpeg: Data) throws -> (width: Int, height: Int) {
    let properties = try metadata(of: jpeg)
    return (
        try #require(properties[kCGImagePropertyPixelWidth as String] as? Int),
        try #require(properties[kCGImagePropertyPixelHeight as String] as? Int))
}

private func imageType(of jpeg: Data) -> String? {
    guard let source = try? imageSource(jpeg) else { return nil }
    return CGImageSourceGetType(source) as String?
}

private func imageSource(_ data: Data) throws -> CGImageSource {
    try #require(CGImageSourceCreateWithData(data as CFData, nil))
}
