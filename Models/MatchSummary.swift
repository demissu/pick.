import Foundation

struct MatchSummary: Equatable, Sendable {
    var matched: Int?
    var missing: Int?
    var ambiguous: Int?
    var total: Int?

    static let unavailable = MatchSummary(
        matched: nil,
        missing: nil,
        ambiguous: nil,
        total: nil
    )

    static func completed(from output: MatchingOutput) -> MatchSummary {
        MatchSummary(
            matched: output.matchedCount,
            missing: output.missingCount,
            ambiguous: output.ambiguousCount,
            total: output.results.count
        )
    }

    func displayValue(for value: Int?) -> String {
        value.map(String.init) ?? "–"
    }
}

