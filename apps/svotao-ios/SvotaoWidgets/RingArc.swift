import NutritionCore
import SwiftUI

struct RingArc: Shape {
    let centreRadius: Double
    let width: Double
    var share = 1.0
    var grooveWidth = 0.0
    var grooveShare = 0.0

    func path(in rect: CGRect) -> Path {
        let band = stroke(share: share, width: width, in: rect)
        guard grooveShare > 0 else { return band }
        return band.subtracting(stroke(share: grooveShare, width: grooveWidth, in: rect))
    }

    private func stroke(share: Double, width: Double, in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / WidgetRings.side
        var arc = Path()
        arc.addArc(
            center: CGPoint(x: rect.midX, y: rect.midY),
            radius: centreRadius * scale,
            startAngle: .degrees(135),
            endAngle: .degrees(135 + 360 * WidgetRings.sweep * share),
            clockwise: false)
        return arc.strokedPath(StrokeStyle(lineWidth: width * scale, lineCap: .round))
    }
}
