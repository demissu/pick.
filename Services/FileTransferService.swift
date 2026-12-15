import CryptoKit
import Foundation

struct FileTransferService: Sendable {
    typealias ProgressHandler = @Sendable (TransferProgress) async -> Void
    typealias BeforePublishHandler = @Sendable (TransferPlanItem) throws -> Void

    private let hasher: any FileDigesting
    private let beforePublish: BeforePublishHandler?
    private let chunkSize = 1_048_576

    init(
        hasher: any FileDigesting = StreamingFileHasher(),
        beforePublish: BeforePublishHandler? = nil
    ) {
        self.hasher = hasher
        self.beforePublish = beforePublish
    }

    func transfer(
        plan: TransferPlan,
        progress: @escaping ProgressHandler
    ) async -> TransferReport {
        let worker = Task.detached(priority: .userInitiated) {
            await performTransfer(plan: plan, progress: progress)
        }

        return await withTaskCancellationHandler {
            await worker.value
        } onCancel: {
            worker.cancel()
        }
    }

    private func performTransfer(
        plan: TransferPlan,
        progress: @escaping ProgressHandler
    ) async -> TransferReport {
        var entries = plan.preliminaryEntries
        var cumulativeBytes: Int64 = 0
        var completedFiles = 0
        var wasCancelled = false

        await progress(
            TransferProgress(
                currentFilename: nil,
                completedFileCount: 0,
                totalFileCount: plan.items.count,
                bytesProcessed: 0,
                totalBytes: plan.totalBytes
            )
        )

        for (index, item) in plan.items.enumerated() {
            if Task<Never, Never>.isCancelled {
                wasCancelled = true
                entries.append(contentsOf: cancelledEntries(for: plan.items[index...], plan: plan))
                break
            }

            let bytesBeforeItem = cumulativeBytes
            var latestItemBytes: Int64 = 0

            do {
                let status = try await copy(
                    item: item,
                    plan: plan,
                    progress: { itemBytes in
                        latestItemBytes = itemBytes
                        await progress(
                            TransferProgress(
                                currentFilename: item.source.filename,
                                completedFileCount: completedFiles,
                                totalFileCount: plan.items.count,
                                bytesProcessed: bytesBeforeItem + itemBytes,
                                totalBytes: plan.totalBytes
                            )
                        )
                    }
                )

                if status == .copied {
                    cumulativeBytes += item.source.fileSize
                }
                completedFiles += 1
                entries.append(reportEntry(for: item, plan: plan, status: status, error: nil))
            } catch is CancellationError {
                wasCancelled = true
                entries.append(contentsOf: cancelledEntries(for: plan.items[index...], plan: plan))
                break
            } catch {
                cumulativeBytes += latestItemBytes
                completedFiles += 1
                let status = collisionStatus(for: error)
                entries.append(
                    reportEntry(
                        for: item,
                        plan: plan,
                        status: status,
                        error: error.localizedDescription
                    )
                )
            }

            await progress(
                TransferProgress(
                    currentFilename: nil,
                    completedFileCount: completedFiles,
                    totalFileCount: plan.items.count,
                    bytesProcessed: cumulativeBytes,
                    totalBytes: plan.totalBytes
                )
            )
        }

        return TransferReport(
            operationDate: plan.operationDate,
            sourceDirectory: plan.sourceDirectory.path(percentEncoded: false),
            destinationDirectory: plan.destinationDirectory.path(percentEncoded: false),
            entries: entries.sorted { $0.order < $1.order },
            wasCancelled: wasCancelled
        )
    }

    private func copy(
        item: TransferPlanItem,
        plan: TransferPlan,
        progress: @escaping (Int64) async -> Void
    ) async throws -> TransferItemStatus {
        try Task.checkCancellation()
        try validateSourceSnapshot(item.source)

        let fileManager = FileManager()
        guard FileSystemValidation.isDirectory(plan.destinationDirectory) else {
            throw TransferPlanningError.destinationUnavailable
        }

        if fileManager.fileExists(atPath: item.destinationURL.path) {
            return try existingStatus(source: item.source.url, destination: item.destinationURL)
        }

        let stagingURL = plan.destinationDirectory.appending(
            path: ".pick-\(plan.id.uuidString)-\(UUID().uuidString).tmp"
        )
        var shouldCleanStaging = true
        defer {
            if shouldCleanStaging {
                try? fileManager.removeItem(at: stagingURL)
            }
        }

        guard fileManager.createFile(atPath: stagingURL.path, contents: nil) else {
            throw TransferValidationError.stagingCreationFailed
        }

        let sourceHandle = try FileHandle(forReadingFrom: item.source.url)
        let destinationHandle = try FileHandle(forWritingTo: stagingURL)
        var sourceHasher = SHA256()
        var copiedBytes: Int64 = 0

        do {
            while let data = try sourceHandle.read(upToCount: chunkSize), !data.isEmpty {
                try Task.checkCancellation()
                sourceHasher.update(data: data)
                try destinationHandle.write(contentsOf: data)
                copiedBytes += Int64(data.count)
                await progress(copiedBytes)
            }
            try destinationHandle.synchronize()
            try sourceHandle.close()
            try destinationHandle.close()
        } catch {
            try? sourceHandle.close()
            try? destinationHandle.close()
            throw error
        }

        guard copiedBytes == item.source.fileSize else {
            throw TransferValidationError.sourceChanged
        }
        try validateSourceSnapshot(item.source)

        let sourceDigest = sourceHasher.finalize().map { String(format: "%02x", $0) }.joined()
        let stagedDigest = try hasher.sha256(of: stagingURL)
        guard sourceDigest == stagedDigest else {
            throw TransferValidationError.verificationFailed
        }

        if let modificationDate = item.source.modificationDate {
            try fileManager.setAttributes(
                [.modificationDate: modificationDate],
                ofItemAtPath: stagingURL.path
            )
        }

        try beforePublish?(item)
        try Task.checkCancellation()

        if fileManager.fileExists(atPath: item.destinationURL.path) {
            return try existingStatus(source: item.source.url, destination: item.destinationURL)
        }

        do {
            try fileManager.moveItem(
                at: stagingURL,
                to: item.destinationURL
            )
        } catch {
            if fileManager.fileExists(
                atPath: item.destinationURL.path
            ) {
                return try existingStatus(
                    source: item.source.url,
                    destination: item.destinationURL
                )
            }

            throw error
        }

        shouldCleanStaging = false

        guard fileManager.fileExists(
            atPath: item.destinationURL.path
        ) else {
            throw TransferValidationError.verificationFailed
        }

        guard try hasher.sha256(
            of: item.destinationURL
        ) == sourceDigest else {
            throw TransferValidationError.verificationFailed
        }

        return .copied
    }

    private func validateSourceSnapshot(_ source: RawFile) throws {
        var freshURL = source.url
        freshURL.removeAllCachedResourceValues()
        let values = try freshURL.resourceValues(forKeys: [
            .fileSizeKey,
            .contentModificationDateKey,
            .isRegularFileKey,
            .isSymbolicLinkKey
        ])
        guard values.isRegularFile == true, values.isSymbolicLink != true else {
            throw TransferValidationError.sourceChanged
        }
        guard Int64(values.fileSize ?? -1) == source.fileSize else {
            throw TransferValidationError.sourceChanged
        }
        if let expected = source.modificationDate,
           values.contentModificationDate != expected {
            throw TransferValidationError.sourceChanged
        }
    }

    private func existingStatus(source: URL, destination: URL) throws -> TransferItemStatus {
        let sourceSize = try source.resourceValues(forKeys: [.fileSizeKey]).fileSize
        let destinationSize = try destination.resourceValues(forKeys: [.fileSizeKey]).fileSize
        guard sourceSize == destinationSize else {
            throw TransferValidationError.destinationCollision
        }
        guard try hasher.sha256(of: source) == hasher.sha256(of: destination) else {
            throw TransferValidationError.destinationCollision
        }
        return .alreadyPresent
    }

    private func collisionStatus(for error: Error) -> TransferItemStatus {
        if let validation = error as? TransferValidationError,
           validation == .destinationCollision {
            return .conflict
        }
        return .failed
    }

    private func reportEntry(
        for item: TransferPlanItem,
        plan: TransferPlan,
        status: TransferItemStatus,
        error: String?
    ) -> TransferReportEntry {
        TransferReportEntry(
            order: item.order,
            operationDate: plan.operationDate,
            sourceDirectory: plan.sourceDirectory.path(percentEncoded: false),
            destinationDirectory: plan.destinationDirectory.path(percentEncoded: false),
            requestedFilename: item.request.original,
            matchedRawFilename: item.source.filename,
            relativeSourcePath: item.source.relativePath,
            fileSize: item.source.fileSize,
            status: status,
            errorDescription: error
        )
    }

    private func cancelledEntries(
        for items: ArraySlice<TransferPlanItem>,
        plan: TransferPlan
    ) -> [TransferReportEntry] {
        items.map {
            reportEntry(
                for: $0,
                plan: plan,
                status: .cancelledNotProcessed,
                error: "Transfer cancelled by the user."
            )
        }
    }
}

