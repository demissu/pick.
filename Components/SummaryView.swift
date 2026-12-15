import SwiftUI

struct SummaryView: View {
    let summary: MatchSummary

    var body: some View {
        SectionCard(title: "SUMMARY") {
            HStack(spacing: 0) {
                SummaryCounter(label: "Matched", value: summary.displayValue(for: summary.matched))
                Divider().frame(height: 30)
                SummaryCounter(label: "Missing", value: summary.displayValue(for: summary.missing))
                Divider().frame(height: 30)
                SummaryCounter(label: "Ambiguous", value: summary.displayValue(for: summary.ambiguous))
                Divider().frame(height: 30)
                SummaryCounter(label: "Total", value: summary.displayValue(for: summary.total))
            }
        }
    }
}

private struct SummaryCounter: View {
    let label: String
    let value: String

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(DesignTokens.counterFont)
                .monospacedDigit()
            Text(label)
                .font(DesignTokens.captionFont)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

