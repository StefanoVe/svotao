import Foundation
import Testing
@testable import Svotao

struct MacroSplitCase: CustomTestStringConvertible, Sendable {
    let label: String
    let kcalTarget: Int
    let proteinG: Int
    let carbsG: Int
    let fatG: Int
    let expectedShares: [Int]
    let expectedLastSegmentEnd: Double?

    var testDescription: String { label }
}

struct MacroSplitTests {
    @Test(arguments: [
        MacroSplitCase(
            label: "macros below the target leave the ring partly empty",
            kcalTarget: 2000, proteinG: 100, carbsG: 200, fatG: 89,
            expectedShares: [20, 40, 40], expectedLastSegmentEnd: 1),
        MacroSplitCase(
            label: "macros above the target sum over 100 and the ring stops at full",
            kcalTarget: 2000, proteinG: 200, carbsG: 200, fatG: 89,
            expectedShares: [40, 40, 40], expectedLastSegmentEnd: 1),
        MacroSplitCase(
            label: "a zero fat macro gets no segment",
            kcalTarget: 2000, proteinG: 100, carbsG: 100, fatG: 0,
            expectedShares: [20, 20, 0], expectedLastSegmentEnd: 0.4),
        MacroSplitCase(
            label: "a zero target gives no shares and no segments",
            kcalTarget: 0, proteinG: 100, carbsG: 200, fatG: 89,
            expectedShares: [0, 0, 0], expectedLastSegmentEnd: nil),
    ])
    func sharesAndSegmentsFollowTheCalorieTarget(_ testCase: MacroSplitCase) {
        let split = MacroSplit(
            kcalTarget: testCase.kcalTarget, proteinG: testCase.proteinG,
            carbsG: testCase.carbsG, fatG: testCase.fatG)
        let shares = MacroTarget.allCases.map { split.share(of: $0) }
        #expect(shares == testCase.expectedShares)

        if let expectedEnd = testCase.expectedLastSegmentEnd {
            let lastEnd = split.segments.last?.to ?? -1
            #expect(abs(lastEnd - expectedEnd) < 1e-9)
        } else {
            #expect(split.segments.isEmpty)
        }
    }
}
