import Foundation
import MealAssistant
import Testing

@Suite struct EstimateNamingTests {
    @Test func trimsSurroundingWhitespace() {
        #expect(EstimateNaming.key("  Pasta al pomodoro  ") == "pasta al pomodoro")
    }

    @Test func lowercasesTheName() {
        #expect(EstimateNaming.key("PASTA Al Pomodoro") == "pasta al pomodoro")
    }

    @Test func collapsesInnerWhitespaceRuns() {
        #expect(EstimateNaming.key("pasta    al\t pomodoro") == "pasta al pomodoro")
    }

    @Test func keepsDiacritics() {
        #expect(EstimateNaming.key("Caffè") != EstimateNaming.key("caffe"))
        #expect(EstimateNaming.key("Caffè") == "caffè")
    }

    @Test func sameNameIgnoringCaseAndSpacesGivesEqualKeys() {
        #expect(EstimateNaming.key("  Pasta al pomodoro ") == EstimateNaming.key("pasta al pomodoro"))
    }

    @Test func emptyAndBlankNamesGiveEmptyKey() {
        #expect(EstimateNaming.key("   ") == "")
        #expect(EstimateNaming.key("") == "")
    }

    @Test func lowercasingIsLocaleIndependent() {
        #expect(EstimateNaming.key("ISTANBUL") == "istanbul")
    }
}
