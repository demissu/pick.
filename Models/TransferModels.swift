import Foundation

enum TransferState: Equatable, Sendable {
    case idle
    case planning
    case awaitingConfirmation
    case transferring
    case completed
    case cancelled
    case failed

    var isBusy: Bool {
        self == .planning || self == .awaitingConfirmation || self == .transferring
    }
}

struct TransferProgress: Equatable, Sendable {
    var currentFilename: String?
    var completedFileCount: Int
    var totalFileCount: Int
    var bytesProcessed: Int64
    var totalBytes: Int64

    static let zero = TransferProgress(
        currentFilename: nil,
        completedFileCount: 0,
        totalFileCount: 0,
        bytesProcessed: 0,
        totalBytes: 0
    )

    var fraction: Double {
        guard totalBytes > 0 else {
            return totalFileCount == 0 ? 0 : Double(completedFileCount) / Double(totalFileCount)
        }
        return min(max(Double(bytesProcessed) / Double(totalBytes), 0), 1)
    }

    var percentage: Double {
        fraction * 100
    }
}

struct TransferPlanItem: Equatable, Sendable, Identifiable {
    var id: URL { source.url }

    let order: Int
    let request: RequestedFilename
    let source: RawFile
    let destinationURL: URL
}

struct TransferPlan: Equatable, Sendable, Identifiable {
    let id: UUID
    let operationDate: Date
    let sourceDirectory: URL
    let destinationDirectory: URL
    let items: [TransferPlanItem]
    let preliminaryEntries: [TransferReportEntry]

    var totalBytes: Int64 {
        items.reduce(0) { $0 + $1.source.fileSize }
    }

    var missingCount: Int {
        preliminaryEntries.filter { $0.status == .missing }.count
    }

    var unresolvedCount: Int {
        preliminaryEntries.filter { $0.status == .unresolved }.count
    }

    var conflictCount: Int {
        preliminaryEntries.filter { $0.status == .conflict }.count
    }

    var failedCount: Int {
        preliminaryEntries.filter { $0.status == .failed }.count
    }

    var isPartial: Bool {
        missingCount + unresolvedCount + conflictCount + failedCount > 0
    }
}

enum TransferItemStatus: String, CaseIterable, Equatable, Sendable {
    case copied = "Copied"
    case alreadyPresent = "Already Present"
    case missing = "Missing"
    case unresolved = "Unresolved"
    case conflict = "Conflict"
    case failed = "Failed"
    case cancelledNotProcessed = "Cancelled / Not Processed"
}

struct TransferReportEntry: Equatable, Sendable, Identifiable {
    var id: String { "\(order)-\(requestedFilename)-\(status.rawValue)" }

    let order: Int
    let operationDate: Date
    let sourceDirectory: String
    let destinationDirectory: String
    let requestedFilename: String
    let matchedRawFilename: String?
    let relativeSourcePath: String?
    let fileSize: Int64?
    let status: TransferItemStatus
    let errorDescription: String?
}

struct TransferReport: Equatable, Sendable {
    let operationDate: Date
    let sourceDirectory: String
    let destinationDirectory: String
    let entries: [TransferReportEntry]
    let wasCancelled: Bool

    func count(_ status: TransferItemStatus) -> Int {
        entries.filter { $0.status == status }.count
    }
}

