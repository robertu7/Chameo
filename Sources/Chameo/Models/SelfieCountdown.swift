// Advance on face observations so the shutter always uses a fresh framing decision.
struct SelfieCountdown {
    private var steadySince: ContinuousClock.Instant?
    private var lastInGuide: ContinuousClock.Instant?
    private var deadline: ContinuousClock.Instant?
    private(set) var displayedCount: Int?

    mutating func update(ready: Bool, inGuide: Bool, at now: ContinuousClock.Instant) -> Bool {
        if let lastInGuide, now - lastInGuide > .seconds(1) {
            self = SelfieCountdown()
        }
        if inGuide { lastInGuide = now }

        guard let deadline else {
            guard ready, inGuide else {
                steadySince = nil
                return false
            }
            let start = steadySince ?? now
            steadySince = start
            if now - start >= .milliseconds(500) {
                self.deadline = now + .seconds(3)
                displayedCount = 3
            }
            return false
        }

        let remaining = now.duration(to: deadline)
        if remaining <= .zero && inGuide {
            self = SelfieCountdown()
            return true
        }
        if remaining > .seconds(2) { displayedCount = 3 }
        else if remaining > .seconds(1) { displayedCount = 2 }
        else { displayedCount = 1 }
        return false
    }
}
