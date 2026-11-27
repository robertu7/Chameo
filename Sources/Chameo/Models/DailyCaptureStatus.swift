import ChameoCore

extension DailyCaptureStatus {
    var accessibilityDescription: String {
        switch self {
        case .captured:
            return L10n.string("Captured")
        case .pendingToday:
            return L10n.string("Not captured yet")
        case .missed:
            return L10n.string("Missed")
        case .future:
            return L10n.string("Future")
        case .outsideTracking:
            return L10n.string("Before tracking began")
        case .unknown:
            return L10n.string("Status unavailable")
        }
    }
}
