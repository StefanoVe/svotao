import Testing

struct Row<Value: Sendable>: Sendable, CustomTestStringConvertible {
    let testDescription: String
    let value: Value

    init(_ testDescription: String, _ value: Value) {
        self.testDescription = testDescription
        self.value = value
    }
}
