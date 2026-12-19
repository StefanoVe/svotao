import Foundation
import MealAssistant
import Testing

private let estimateNamingRows: [Row<(raw: String, expected: String)>] = [
    Row("  Pasta al pomodoro  ", ("  Pasta al pomodoro  ", "pasta al pomodoro")),
    Row("PASTA Al Pomodoro", ("PASTA Al Pomodoro", "pasta al pomodoro")),
    Row("pasta    al\t pomodoro", ("pasta    al\t pomodoro", "pasta al pomodoro")),
    Row("Caffè", ("Caffè", "caffè")),
    Row("   ", ("   ", "")),
    Row("empty", ("", "")),
    Row("ISTANBUL", ("ISTANBUL", "istanbul")),
]

@Suite struct EstimateNamingTests {
    @Test(arguments: estimateNamingRows)
    func keyTrimsCollapsesAndLowercasesWithoutDroppingDiacritics(_ row: Row<(raw: String, expected: String)>) {
        #expect(EstimateNaming.key(row.value.raw) == row.value.expected)
    }
}
