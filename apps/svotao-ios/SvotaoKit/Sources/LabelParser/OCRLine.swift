import Foundation

/// Position of a recognised text line, normalised to 0–1 with the origin at the top-left.
public struct BoundingBox: Codable, Sendable, Hashable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var midX: Double { x + width / 2 }
    public var midY: Double { y + height / 2 }
}

/// One line of OCR output: the recognised text, where it is, and the recogniser's confidence (0–1).
public struct OCRLine: Codable, Sendable, Hashable {
    public var text: String
    public var box: BoundingBox
    public var confidence: Double

    public init(text: String, box: BoundingBox, confidence: Double = 1) {
        self.text = text
        self.box = box
        self.confidence = confidence
    }
}
