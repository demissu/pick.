import Foundation

struct MatchingEngine: Sendable {
    func match(
        requests: [RequestedFilename],
        index: RawFileIndex
    ) throws -> MatchingOutput {
        var seen = Set<String>()
        var results: [MatchingResult] = []
        var totalMatchedFileSize: Int64 = 0

        for request in requests {
            try Task.checkCancellation()
            guard seen.insert(request.normalizedBasename).inserted else { continue }

            let candidates = (index.filesByBasename[request.normalizedBasename] ?? [])
                .sorted(by: DeterministicOrdering.rawFiles)
            let status: MatchStatus

            switch candidates.count {
            case 0:
                status = .missing
            case 1:
                status = .matched
                totalMatchedFileSize += candidates[0].fileSize
            default:
                status = .ambiguous
            }

            results.append(
                MatchingResult(request: request, status: status, candidates: candidates)
            )
        }

        return MatchingOutput(
            results: results,
            matchedCount: results.filter { $0.status == .matched }.count,
            missingCount: results.filter { $0.status == .missing }.count,
            ambiguousCount: results.filter { $0.status == .ambiguous }.count,
            totalMatchedFileSize: totalMatchedFileSize
        )
    }

    func matchOffMain(
        requests: [RequestedFilename],
        index: RawFileIndex
    ) async throws -> MatchingOutput {
        let worker = Task.detached(priority: .userInitiated) {
            try match(requests: requests, index: index)
        }

        return try await withTaskCancellationHandler {
            try await worker.value
        } onCancel: {
            worker.cancel()
        }
    }
}

