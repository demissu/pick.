import Foundation

protocol DiskCapacityProviding: Sendable {
    func availableCapacity(at directory: URL) throws -> Int64
}

protocol TransferPlanning: Sendable {
    func plan(
        results: [MatchingResult],
        resolutions: [String: URL],
        sourceDirectory: URL,
        destinationDirectory: URL
    ) async throws -> TransferPlan
}

struct SystemDiskCapacityProvider: DiskCapacityProviding, Sendable {
    func availableCapacity(at directory: URL) throws -> Int64 {
        let attributes = try FileManager.default.attributesOfFileSystem(
            forPath: directory.path(percentEncoded: false)
        )
        return (attributes[.systemFreeSize] as? NSNumber)?.int64Value ?? 0
    }
}

enum TransferPlanningError: LocalizedError, Equatable {
    case sourceUnavailable
    case destinationUnavailable
    case destinationNotWritable
    case sameSourceAndDestination
    case destinationInsideSource
    case insufficientCapacity(required: Int64, available: Int64)
    case nothingTransferable

    var errorDescription: String? {
        switch self {
        case .sourceUnavailable:
            "The source directory is unavailable or unreadable."
        case .destinationUnavailable:
            "The destination directory is unavailable."
        case .destinationNotWritable:
            "The destination directory is not writable."
        case .sameSourceAndDestination:
            "Source and destination must be different directories."
        case .destinationInsideSource:
            "The destination cannot be located inside the source directory."
        case let .insufficientCapacity(required, available):
            "Not enough destination space. \(formatBytes(required)) required; \(formatBytes(available)) available."
        case .nothingTransferable:
            "There are no transferable RAW files in this selection."
        }
    }
}

struct TransferPlanner: TransferPlanning, Sendable {
    let capacityProvider: any DiskCapacityProviding
    let hasher: any FileDigesting

    init(
        capacityProvider: any DiskCapacityProviding = SystemDiskCapacityProvider(),
        hasher: any FileDigesting = StreamingFileHasher()
    ) {
        self.capacityProvider = capacityProvider
        self.hasher = hasher
    }

    func plan(
        results: [MatchingResult],
        resolutions: [String: URL],
        sourceDirectory: URL,
        destinationDirectory: URL
    ) async throws -> TransferPlan {
        let worker = Task.detached(priority: .userInitiated) {
            try buildPlan(
                results: results,
                resolutions: resolutions,
                sourceDirectory: sourceDirectory,
                destinationDirectory: destinationDirectory
            )
        }

        return try await withTaskCancellationHandler {
            try await worker.value
        } onCancel: {
            worker.cancel()
        }
    }

    private func buildPlan(
        results: [MatchingResult],
        resolutions: [String: URL],
        sourceDirectory: URL,
        destinationDirectory: URL
    ) throws -> TransferPlan {
        try Task.checkCancellation()
        let fileManager = FileManager()
        let source = sourceDirectory.resolvingSymlinksInPath().standardizedFileURL
        let destination = destinationDirectory.resolvingSymlinksInPath().standardizedFileURL

        guard FileSystemValidation.isDirectory(source), fileManager.isReadableFile(atPath: source.path) else {
            throw TransferPlanningError.sourceUnavailable
        }
        guard FileSystemValidation.isDirectory(destination) else {
            throw TransferPlanningError.destinationUnavailable
        }
        guard fileManager.isWritableFile(atPath: destination.path) else {
            throw TransferPlanningError.destinationNotWritable
        }
        if sameFileSystemItem(source, destination) {
            throw TransferPlanningError.sameSourceAndDestination
        }
        if destination.pathComponents.starts(with: source.pathComponents) {
            throw TransferPlanningError.destinationInsideSource
        }

        let operationDate = Date()
        var items: [TransferPlanItem] = []
        var preliminary: [TransferReportEntry] = []
        var seenSources = Set<URL>()
        var destinationNames = Set<String>()

        for (order, result) in results.enumerated() {
            try Task.checkCancellation()

            guard let rawFile = selectedFile(for: result, resolutions: resolutions) else {
                let status: TransferItemStatus = result.status == .missing ? .missing : .unresolved
                preliminary.append(
                    makeEntry(
                        order: order,
                        date: operationDate,
                        sourceDirectory: source,
                        destinationDirectory: destination,
                        request: result.request,
                        rawFile: nil,
                        status: status,
                        error: nil
                    )
                )
                continue
            }

            let canonicalSource = rawFile.url.resolvingSymlinksInPath().standardizedFileURL
            guard seenSources.insert(canonicalSource).inserted else { continue }

            do {
                try validateSource(rawFile)
            } catch {
                preliminary.append(
                    makeEntry(
                        order: order,
                        date: operationDate,
                        sourceDirectory: source,
                        destinationDirectory: destination,
                        request: result.request,
                        rawFile: rawFile,
                        status: .failed,
                        error: error.localizedDescription
                    )
                )
                continue
            }

            let destinationURL = destination.appending(path: rawFile.filename)
            if fileManager.fileExists(atPath: destinationURL.path),
               sameFileSystemItem(canonicalSource, destinationURL) {
                preliminary.append(
                    makeEntry(
                        order: order,
                        date: operationDate,
                        sourceDirectory: source,
                        destinationDirectory: destination,
                        request: result.request,
                        rawFile: rawFile,
                        status: .conflict,
                        error: "Source and destination file are identical."
                    )
                )
                continue
            }

            let destinationKey = rawFile.filename.folding(
                options: [.caseInsensitive],
                locale: FilenameNormalizer.matchingLocale
            )
            guard destinationNames.insert(destinationKey).inserted else {
                preliminary.append(
                    makeEntry(
                        order: order,
                        date: operationDate,
                        sourceDirectory: source,
                        destinationDirectory: destination,
                        request: result.request,
                        rawFile: rawFile,
                        status: .conflict,
                        error: "Multiple selected files have the same destination filename."
                    )
                )
                continue
            }

            if fileManager.fileExists(atPath: destinationURL.path) {
                let identical = try filesAreIdentical(rawFile.url, destinationURL)
                preliminary.append(
                    makeEntry(
                        order: order,
                        date: operationDate,
                        sourceDirectory: source,
                        destinationDirectory: destination,
                        request: result.request,
                        rawFile: rawFile,
                        status: identical ? .alreadyPresent : .conflict,
                        error: identical ? nil : "A different file already exists at the destination."
                    )
                )
                continue
            }

            items.append(
                TransferPlanItem(
                    order: order,
                    request: result.request,
                    source: rawFile,
                    destinationURL: destinationURL
                )
            )
        }

        guard !items.isEmpty || preliminary.contains(where: {
            $0.status == .alreadyPresent || $0.status == .conflict || $0.status == .failed
        }) else {
            throw TransferPlanningError.nothingTransferable
        }

        let required = items.reduce(Int64(0)) { $0 + $1.source.fileSize }
        let available = try capacityProvider.availableCapacity(at: destination)
        guard available >= required else {
            throw TransferPlanningError.insufficientCapacity(required: required, available: available)
        }

        return TransferPlan(
            id: UUID(),
            operationDate: operationDate,
            sourceDirectory: source,
            destinationDirectory: destination,
            items: items,
            preliminaryEntries: preliminary
        )
    }

    private func selectedFile(
        for result: MatchingResult,
        resolutions: [String: URL]
    ) -> RawFile? {
        if let matched = result.matchedFile {
            return matched
        }
        guard result.status == .ambiguous, let selectedURL = resolutions[result.id] else {
            return nil
        }
        return result.candidates.first { $0.url == selectedURL }
    }

    private func validateSource(_ rawFile: RawFile) throws {
        let keys: Set<URLResourceKey> = [
            .isRegularFileKey,
            .isSymbolicLinkKey,
            .fileSizeKey,
            .contentModificationDateKey
        ]
        var freshURL = rawFile.url
        freshURL.removeAllCachedResourceValues()
        let values = try freshURL.resourceValues(forKeys: keys)
        guard values.isRegularFile == true, values.isSymbolicLink != true else {
            throw CocoaError(.fileReadUnsupportedScheme)
        }
        guard RawFile.supportedExtensions.contains(rawFile.url.pathExtension.lowercased()) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        guard Int64(values.fileSize ?? -1) == rawFile.fileSize else {
            throw TransferValidationError.sourceChanged
        }
        if let expected = rawFile.modificationDate,
           values.contentModificationDate != expected {
            throw TransferValidationError.sourceChanged
        }
    }

    private func filesAreIdentical(_ lhs: URL, _ rhs: URL) throws -> Bool {
        let leftSize = try lhs.resourceValues(forKeys: [.fileSizeKey]).fileSize
        let rightSize = try rhs.resourceValues(forKeys: [.fileSizeKey]).fileSize
        guard leftSize == rightSize else { return false }
        return try hasher.sha256(of: lhs) == hasher.sha256(of: rhs)
    }
}

enum TransferValidationError: LocalizedError, Equatable {
    case sourceChanged
    case verificationFailed
    case destinationCollision
    case stagingCreationFailed

    var errorDescription: String? {
        switch self {
        case .sourceChanged: "The source file changed after matching."
        case .verificationFailed: "Copied data failed SHA-256 verification."
        case .destinationCollision: "A different file appeared at the destination."
        case .stagingCreationFailed: "A temporary destination file could not be created."
        }
    }
}

private func makeEntry(
    order: Int,
    date: Date,
    sourceDirectory: URL,
    destinationDirectory: URL,
    request: RequestedFilename,
    rawFile: RawFile?,
    status: TransferItemStatus,
    error: String?
) -> TransferReportEntry {
    TransferReportEntry(
        order: order,
        operationDate: date,
        sourceDirectory: sourceDirectory.path(percentEncoded: false),
        destinationDirectory: destinationDirectory.path(percentEncoded: false),
        requestedFilename: request.original,
        matchedRawFilename: rawFile?.filename,
        relativeSourcePath: rawFile?.relativePath,
        fileSize: rawFile?.fileSize,
        status: status,
        errorDescription: error
    )
}

private func formatBytes(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
}

private func sameFileSystemItem(_ lhs: URL, _ rhs: URL) -> Bool {
    let left = lhs.resolvingSymlinksInPath().standardizedFileURL
    let right = rhs.resolvingSymlinksInPath().standardizedFileURL
    if left == right { return true }

    let leftIdentifier = try? left.resourceValues(forKeys: [.fileResourceIdentifierKey])
        .fileResourceIdentifier as? AnyHashable
    let rightIdentifier = try? right.resourceValues(forKeys: [.fileResourceIdentifierKey])
        .fileResourceIdentifier as? AnyHashable
    return leftIdentifier != nil && leftIdentifier == rightIdentifier
}

