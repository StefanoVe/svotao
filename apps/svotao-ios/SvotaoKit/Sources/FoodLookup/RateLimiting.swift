import Foundation

/// Client-side token bucket. Holds up to `capacity` tokens and refills continuously so that a full
/// bucket is restored over `refillPer` (for example 15 tokens over 60 s for 15 requests per minute).
public actor TokenBucket {
    private let capacity: Double
    private let refillPerSecond: Double
    private let now: @Sendable () -> ContinuousClock.Instant
    private var tokens: Double
    private var last: ContinuousClock.Instant

    public init(
        capacity: Int,
        refillPer: Duration,
        now: @escaping @Sendable () -> ContinuousClock.Instant = { ContinuousClock.now }
    ) {
        precondition(capacity > 0, "TokenBucket capacity must be positive")
        let windowSeconds = Self.seconds(of: refillPer)
        precondition(windowSeconds > 0, "TokenBucket refill window must be positive")
        self.capacity = Double(capacity)
        self.refillPerSecond = Double(capacity) / windowSeconds
        self.now = now
        self.tokens = Double(capacity)
        self.last = now()
    }

    /// True when a token is available now. Does not take it.
    public func hasToken() -> Bool {
        refill()
        return tokens >= 1
    }

    /// Takes one token. Returns `nil` when the request is allowed, otherwise the time until one token is back.
    public func take() -> Duration? {
        refill()
        if tokens >= 1 {
            tokens -= 1
            return nil
        }
        let waitSeconds = (1 - tokens) / refillPerSecond
        return .milliseconds(Int((waitSeconds * 1000).rounded(.up)))
    }

    private func refill() {
        let current = now()
        let elapsed = max(0, Self.seconds(of: last.duration(to: current)))
        tokens = min(capacity, tokens + elapsed * refillPerSecond)
        last = current
    }

    private static func seconds(of duration: Duration) -> Double {
        let parts = duration.components
        return Double(parts.seconds) + Double(parts.attoseconds) / 1e18
    }
}

/// Checks the shape and the check digit of a barcode before it is sent (contract: barcode lookup).
public enum BarcodeValidator {
    /// True for 8 to 14 ASCII digits. For the GTIN lengths 8, 12, 13 and 14 the mod-10 check digit must be valid.
    public static func isValid(_ code: String) -> Bool {
        let digits = code.unicodeScalars.map { $0.value }
        guard (8...14).contains(digits.count),
              digits.allSatisfy({ (48...57).contains($0) })
        else { return false }

        let values = digits.map { Int($0 - 48) }
        guard [8, 12, 13, 14].contains(values.count) else { return true }

        let body = values.dropLast()
        var sum = 0
        for (offset, digit) in body.reversed().enumerated() {
            sum += digit * (offset % 2 == 0 ? 3 : 1)
        }
        let check = (10 - sum % 10) % 10
        return values.last == check
    }
}
