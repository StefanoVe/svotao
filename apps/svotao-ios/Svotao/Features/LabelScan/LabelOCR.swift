import CoreGraphics
import Foundation
import LabelParser
import Vision

#if canImport(UIKit)
import UIKit
#endif

/// Text recognition for nutrition labels, on device (Vision, Italian and English).
///
/// Uses `RecognizeTextRequest` (iOS 27 SDK, async `perform(on:)`). The document request with
/// table output (`RecognizeDocumentsRequest`) exists too, but its cells need extra mapping
/// to `OCRLine`, so plain line recognition is used: `LabelParser` works from lines and boxes.
enum LabelOCR {
    /// Languages the nutrition tables are written in.
    static let languages = ["it-IT", "en-US"]

    /// Recognises the text lines of a still image. Boxes are normalised with the origin at the
    /// top-left; Vision reports them with the origin at the bottom-left, so y = 1 − maxY.
    static func recognize(_ image: CGImage) async throws -> [OCRLine] {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = languages.map { Locale.Language(identifier: $0) }
        request.automaticallyDetectsLanguage = false
        request.usesLanguageCorrection = true

        let observations = try await request.perform(on: image)
        return observations.compactMap { observation in
            guard let best = observation.topCandidates(1).first else { return nil }
            let rect = observation.boundingBox.cgRect
            return OCRLine(
                text: best.string,
                box: BoundingBox(x: rect.minX, y: 1 - rect.maxY, width: rect.width, height: rect.height),
                confidence: Double(best.confidence))
        }
    }
}

#if canImport(UIKit)
enum LabelImage {
    /// A CGImage with the orientation applied, for images that come from the camera or the photo
    /// library. Returns nil when the image cannot be drawn.
    static func cgImage(from image: UIImage) -> CGImage? {
        if image.imageOrientation == .up, let cg = image.cgImage { return cg }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = image.scale
        let rendered = UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
        return rendered.cgImage
    }
}
#endif

#if DEBUG
import SwiftUI

/// DEBUG only: writes the OCR lines of one label as JSON, so they can be added to the test
/// corpus (`<id>.ocr.json`, T021). Offered with a share sheet from the review screen.
enum LabelOCRDump {
    static func json(for lines: [OCRLine]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(lines)
    }

    /// Writes the JSON to the temporary directory and returns its URL.
    static func file(for lines: [OCRLine], named name: String = "label") throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(name).ocr.json")
        try json(for: lines).write(to: url, options: .atomic)
        return url
    }
}

/// DEBUG only: a share button for the OCR JSON of the label being reviewed.
struct LabelOCRDebugShareLink: View {
    let lines: [OCRLine]

    var body: some View {
        if let url = try? LabelOCRDump.file(for: lines, named: "label-\(lines.count)") {
            ShareLink(item: url, preview: SharePreview("OCR etichetta")) {
                Label("Esporta OCR (debug)", systemImage: "square.and.arrow.up")
            }
        } else {
            Text("Esportazione OCR non disponibile").foregroundStyle(.secondary)
        }
    }
}
#endif
