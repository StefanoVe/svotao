import MealAssistant
import Testing

@Suite struct AssistantAvailabilityTests {
    private let validAddress = "https://bridge.example"

    @Test func availableWhenSwitchAddressAndPasswordArePresent() {
        let state = AssistantAvailability.resolve(
            isSwitchOn: true, addressText: validAddress,
            credentials: FakeCredentialSource(storedPassword: "fake-password-in-memory"))
        #expect(state == .available)
    }

    @Test func offWhenTheSwitchIsOff() {
        let state = AssistantAvailability.resolve(
            isSwitchOn: false, addressText: validAddress,
            credentials: FakeCredentialSource(storedPassword: "fake-password-in-memory"))
        #expect(state == .off)
    }

    @Test func offWhenTheSwitchIsOffEvenWithoutAddressOrPassword() {
        let state = AssistantAvailability.resolve(
            isSwitchOn: false, addressText: "", credentials: FakeCredentialSource(storedPassword: nil))
        #expect(state == .off)
    }

    @Test(arguments: ["", "   ", "http://bridge.example", "https://user@bridge.example", "not a url"])
    func notConfiguredWhenTheAddressIsInvalid(address: String) {
        let state = AssistantAvailability.resolve(
            isSwitchOn: true, addressText: address,
            credentials: FakeCredentialSource(storedPassword: "fake-password-in-memory"))
        #expect(state == .notConfigured)
    }

    @Test(arguments: [nil, "", "   \n"] as [String?])
    func notConfiguredWhenThePasswordIsAbsentOrBlank(password: String?) {
        let state = AssistantAvailability.resolve(
            isSwitchOn: true, addressText: validAddress,
            credentials: FakeCredentialSource(storedPassword: password))
        #expect(state == .notConfigured)
    }

    @Test func surroundingWhitespaceInTheAddressIsAccepted() {
        let state = AssistantAvailability.resolve(
            isSwitchOn: true, addressText: "  \(validAddress)  ",
            credentials: FakeCredentialSource(storedPassword: "fake-password-in-memory"))
        #expect(state == .available)
    }
}
