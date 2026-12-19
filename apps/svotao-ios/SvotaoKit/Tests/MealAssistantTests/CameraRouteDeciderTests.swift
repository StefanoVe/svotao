import MealAssistant
import Testing

typealias RouteInput = (validBarcode: Bool, isNutritionTable: Bool, assistantAvailable: Bool, forcedClaude: Bool, expected: CameraRoute)

private let cameraRouteRows: [Row<RouteInput>] = [
    Row("a valid barcode wins over a table", (true, true, true, false, .barcode)),
    Row("a valid barcode wins without the assistant", (true, false, false, false, .barcode)),
    Row("a table wins over Claude", (false, true, true, false, .labelTable)),
    Row("a table works with the assistant off", (false, true, false, false, .labelTable)),
    Row("neither with the assistant available goes to Claude", (false, false, true, false, .claude)),
    Row("neither with the assistant off is not recognised", (false, false, false, false, .notRecognised)),
    Row("a barcode and a table with the assistant off never reach Claude", (true, true, false, false, .barcode)),
    Row("forced Claude skips the barcode and the table", (true, true, true, true, .claude)),
    Row("forced Claude with the assistant off is not recognised", (true, true, false, true, .notRecognised)),
]

@Suite struct CameraRouteDeciderTests {
    @Test(arguments: cameraRouteRows)
    func routeFollowsBarcodeTableAssistantAndForcing(_ row: Row<RouteInput>) {
        let route = CameraRouteDecider.decide(
            validBarcode: row.value.validBarcode, isNutritionTable: row.value.isNutritionTable, assistantAvailable: row.value.assistantAvailable,
            forcedClaude: row.value.forcedClaude)
        #expect(route == row.value.expected)
    }
}
