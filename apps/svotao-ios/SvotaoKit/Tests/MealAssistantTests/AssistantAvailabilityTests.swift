import MealAssistant
import Testing

typealias AvailabilityInput = (isSwitchOn: Bool, address: String, password: String?, expected: AssistantAvailability)

private let validAddress = "https://bridge.example"
private let password = "fake-password-in-memory"

private func availability(
    _ label: String, on: Bool = true, address: String = validAddress, password: String? = password, _ expected: AssistantAvailability
) -> Row<AvailabilityInput> {
    Row(label, (on, address, password, expected))
}

private let availabilityRows: [Row<AvailabilityInput>] = [
    availability("available when switch, address and password are present", .available),
    availability("off when the switch is off", on: false, .off),
    availability("off when the switch is off even without address or password", on: false, address: "", password: nil, .off),
    availability("not configured with an empty address", address: "", .notConfigured),
    availability("not configured with a whitespace address", address: "   ", .notConfigured),
    availability("not configured with an http address", address: "http://bridge.example", .notConfigured),
    availability("not configured with user info in the address", address: "https://user@bridge.example", .notConfigured),
    availability("not configured with a non-URL address", address: "not a url", .notConfigured),
    availability("not configured without a password", password: nil, .notConfigured),
    availability("not configured with an empty password", password: "", .notConfigured),
    availability("not configured with a blank password", password: "   \n", .notConfigured),
    availability("surrounding whitespace in the address is accepted", address: "  \(validAddress)  ", .available),
]

@Suite struct AssistantAvailabilityTests {
    @Test(arguments: availabilityRows)
    func availabilityResolvesFromSwitchAddressAndPassword(_ row: Row<AvailabilityInput>) {
        let state = AssistantAvailability.resolve(
            isSwitchOn: row.value.isSwitchOn, addressText: row.value.address, credentials: FakeCredentialSource(storedPassword: row.value.password))
        #expect(state == row.value.expected)
    }
}
