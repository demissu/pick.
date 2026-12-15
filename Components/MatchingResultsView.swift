import SwiftUI

struct MatchingResultsView: View {
    enum Filter: String, CaseIterable, Identifiable {
        case all = "All"
        case matched = "Matched"
        case missing = "Missing"
        case ambiguous = "Ambiguous"

        var id: Self { self }
    }

    let results: [MatchingResult]
    let resolutions: [String: URL]
    let isSelectionDisabled: Bool
    let onSelectCandidate: (String, URL) -> Void
    let onClearCandidate: (String) -> Void
    @State private var filter = Filter.all

    private var filteredResults: [MatchingResult] {
        switch filter {
        case .all:
            results
        case .matched:
            results.filter { $0.status == .matched || resolutions[$0.id] != nil }
        case .missing:
            results.filter { $0.status == .missing }
        case .ambiguous:
            results.filter { $0.status == .ambiguous && resolutions[$0.id] == nil }
        }
    }

    var body: some View {
        SectionCard(title: "RESULTS") {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Result filter", selection: $filter) {
                    ForEach(Filter.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                if filteredResults.isEmpty {
                    Text("No results in this filter.")
                        .font(DesignTokens.bodyFont)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 64)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(filteredResults) { result in
                                MatchingResultRow(
                                    result: result,
                                    selectedCandidateURL: resolutions[result.id],
                                    isSelectionDisabled: isSelectionDisabled,
                                    onSelectCandidate: { onSelectCandidate(result.id, $0) },
                                    onClearCandidate: { onClearCandidate(result.id) }
                                )
                                if result.id != filteredResults.last?.id {
                                    Divider()
                                }
                            }
                        }
                    }
                    .frame(maxHeight: .infinity)
                }
            }
        }
    }
}

private struct MatchingResultRow: View {
    let result: MatchingResult
    let selectedCandidateURL: URL?
    let isSelectionDisabled: Bool
    let onSelectCandidate: (URL) -> Void
    let onClearCandidate: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Circle()
                .fill(statusColor)
                .frame(width: 7, height: 7)
                .padding(.top, 6)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline) {
                    Text(result.request.original)
                        .font(DesignTokens.bodyFont.weight(.semibold))
                        .textSelection(.enabled)

                    Spacer(minLength: 12)

                    Text(displayStatus)
                        .font(DesignTokens.sectionFont)
                        .foregroundStyle(statusColor)
                }

                if result.status == .missing {
                    Text("No exact RAW basename match found.")
                        .font(DesignTokens.captionFont)
                        .foregroundStyle(.secondary)
                } else if result.status == .ambiguous {
                    ForEach(result.candidates, id: \.url) { candidate in
                        Button {
                            onSelectCandidate(candidate.url)
                        } label: {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: selectedCandidateURL == candidate.url ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(selectedCandidateURL == candidate.url ? DesignTokens.successColor : Color.secondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(candidate.filename)
                                        .font(DesignTokens.captionFont.weight(.semibold))
                                    Text(candidate.relativePath)
                                        .font(DesignTokens.captionFont)
                                    Text(candidateMetadata(candidate))
                                        .font(DesignTokens.captionFont)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(isSelectionDisabled)
                    }

                    if selectedCandidateURL != nil {
                        Button("Clear Selection", action: onClearCandidate)
                            .font(DesignTokens.captionFont)
                            .disabled(isSelectionDisabled)
                    }
                } else if let candidate = result.matchedFile {
                    Text(candidate.relativePath)
                        .font(DesignTokens.captionFont)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                    Text(candidateMetadata(candidate))
                        .font(DesignTokens.captionFont)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    private var statusColor: Color {
        if selectedCandidateURL != nil { return DesignTokens.successColor }
        switch result.status {
        case .matched: return DesignTokens.successColor
        case .missing: return DesignTokens.errorColor
        case .ambiguous: return DesignTokens.warningColor
        }
    }

    private var displayStatus: String {
        selectedCandidateURL == nil ? result.status.rawValue.uppercased() : "RESOLVED"
    }

    private func candidateMetadata(_ candidate: RawFile) -> String {
        let size = ByteCountFormatter.string(fromByteCount: candidate.fileSize, countStyle: .file)
        guard let date = candidate.modificationDate else { return size }
        return "\(size) · \(date.formatted(date: .abbreviated, time: .shortened))"
    }
}


