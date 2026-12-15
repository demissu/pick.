import Foundation

enum MatchStatus: String, CaseIterable, Equatable, Sendable, Identifiable {
    case matched
    case missing
    case ambiguous

    var id: Self { self }
}

struct MatchingResult: Equatable, Sendable, Identifiable {
    var id: String { request.normalizedBasename }

    let request: RequestedFilename
    let status: MatchStatus
    let candidates: [RawFile]

    var matchedFile: RawFile? {
        status == .matched ? candidates.first : nil
    }
}

struct MatchingOutput: Equatable, Sendable {
    let results: [MatchingResult]
    let matchedCount: Int
    let missingCount: Int
    let ambiguousCount: Int
    let totalMatchedFileSize: Int64
}

