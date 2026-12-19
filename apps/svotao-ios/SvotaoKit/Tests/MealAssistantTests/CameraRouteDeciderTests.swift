import MealAssistant
import Testing

@Suite struct CameraRouteDeciderTests {
    @Test func validBarcodeWinsOverTable() {
        let route = CameraRouteDecider.decide(
            validBarcode: true, isNutritionTable: true, assistantAvailable: true, forcedClaude: false)
        #expect(route == .barcode)
    }

    @Test func validBarcodeWinsWithoutAssistant() {
        let route = CameraRouteDecider.decide(
            validBarcode: true, isNutritionTable: false, assistantAvailable: false, forcedClaude: false)
        #expect(route == .barcode)
    }

    @Test func tableWinsOverClaude() {
        let route = CameraRouteDecider.decide(
            validBarcode: false, isNutritionTable: true, assistantAvailable: true, forcedClaude: false)
        #expect(route == .labelTable)
    }

    @Test func tableWorksWithAssistantOff() {
        let route = CameraRouteDecider.decide(
            validBarcode: false, isNutritionTable: true, assistantAvailable: false, forcedClaude: false)
        #expect(route == .labelTable)
    }

    @Test func neitherWithAssistantAvailableGoesToClaude() {
        let route = CameraRouteDecider.decide(
            validBarcode: false, isNutritionTable: false, assistantAvailable: true, forcedClaude: false)
        #expect(route == .claude)
    }

    @Test func neitherWithAssistantOffIsNotRecognised() {
        let route = CameraRouteDecider.decide(
            validBarcode: false, isNutritionTable: false, assistantAvailable: false, forcedClaude: false)
        #expect(route == .notRecognised)
    }

    @Test func neverClaudeWhenAssistantIsUnavailable() {
        for validBarcode in [false, true] {
            for isNutritionTable in [false, true] {
                let route = CameraRouteDecider.decide(
                    validBarcode: validBarcode, isNutritionTable: isNutritionTable,
                    assistantAvailable: false, forcedClaude: false)
                #expect(route != .claude)
            }
        }
    }

    @Test func forcedClaudeSkipsBarcodeAndTable() {
        let route = CameraRouteDecider.decide(
            validBarcode: true, isNutritionTable: true, assistantAvailable: true, forcedClaude: true)
        #expect(route == .claude)
    }

    @Test func forcedClaudeWithAssistantOffIsNotRecognised() {
        let route = CameraRouteDecider.decide(
            validBarcode: true, isNutritionTable: true, assistantAvailable: false, forcedClaude: true)
        #expect(route == .notRecognised)
    }
}
