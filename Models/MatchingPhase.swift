import Foundation

enum MatchingPhase: Equatable, Sendable {
    case idle
    case scanning
    case matching
    case completed
    case cancelled
    case failed

    var isRunning: Bool {
        self == .scanning || self == .matching
    }

    var progressLabel: String? {
        switch self {
        case .scanning: "Scanning RAW files…"
        case .matching: "Matching filenames…"
        default: nil
        }
    }
}

