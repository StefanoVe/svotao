import FoodLookup
import Foundation
import LabelParser
import MealAssistant
import UIKit
import Vision

enum StillImageResult: Equatable {
    case barcode(String)
    case labelTable(ParsedLabel, [OCRLine])
    case claude
    case notRecognised
}

enum StillImageRouterError: Error {
    case unreadable
}

enum StillImageRouter {
    static func route(photo: Data, forcedClaude: Bool, assistantAvailable: Bool) async throws -> StillImageResult {
        guard let image = UIImage(data: photo).flatMap({ LabelImage.cgImage(from: $0) }) else {
            throw StillImageRouterError.unreadable
        }
        let barcode = try? await validBarcode(in: image)
        let lines = try await LabelOCR.recognize(image)
        let parsed = LabelParser.parse(lines)
        let route = CameraRouteDecider.decide(
            validBarcode: barcode != nil,
            isNutritionTable: NutritionTableDetector.evaluate(lines: lines, parsed: parsed),
            assistantAvailable: assistantAvailable,
            forcedClaude: forcedClaude)
        return result(for: route, barcode: barcode, parsed: parsed, lines: lines)
    }

    private static func validBarcode(in image: CGImage) async throws -> String? {
        var request = DetectBarcodesRequest()
        request.symbologies = [.ean13, .ean8, .upce, .itf14]
        let observations = try await request.perform(on: image)
        return observations.lazy.compactMap(\.payloadString).first(where: BarcodeValidator.isValid)
    }

    private static func result(
        for route: CameraRoute, barcode: String?, parsed: ParsedLabel, lines: [OCRLine]
    ) -> StillImageResult {
        switch route {
        case .barcode:
            barcode.map(StillImageResult.barcode) ?? .notRecognised
        case .labelTable:
            .labelTable(parsed, lines)
        case .claude:
            .claude
        case .notRecognised:
            .notRecognised
        }
    }
}
