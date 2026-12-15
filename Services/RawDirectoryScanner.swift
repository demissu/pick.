import Foundation

protocol RawDirectoryScanning: Sendable {
    func scan(directory: URL) async throws -> RawFileIndex
}

enum RawDirectoryScannerError: LocalizedError {
    case cannotEnumerate(String)

    var errorDescription: String? {
        switch self {
        case let .cannotEnumerate(path):
            "The source directory could not be scanned: \(path)"
        }
    }
}

struct RawDirectoryScanner: RawDirectoryScanning, Sendable {
    func scan(directory: URL) async throws -> RawFileIndex {
        let worker = Task.detached(priority: .userInitiated) {
            try scanSynchronously(directory: directory)
        }

        return try await withTaskCancellationHandler {
            try await worker.value
        } onCancel: {
            worker.cancel()
        }
    }

    private func scanSynchronously(directory: URL) throws -> RawFileIndex {
        try Task.checkCancellation()

        let fileManager = FileManager()
        let resourceKeys: Set<URLResourceKey> = [
            .fileSizeKey,
            .isDirectoryKey,
            .isRegularFileKey,
            .isSymbolicLinkKey,
            .contentModificationDateKey,
            .nameKey
        ]
        var warnings: [ScanWarning] = []

        guard let enumerator = fileManager.enumerator(
            at: directory,
            includingPropertiesForKeys: Array(resourceKeys),
            options: [.skipsHiddenFiles],
            errorHandler: { url, error in
                warnings.append(
                    ScanWarning(
                        path: relativePath(for: url, under: directory),
                        message: error.localizedDescription
                    )
                )
                return !Task<Never, Never>.isCancelled
            }
        ) else {
            throw RawDirectoryScannerError.cannotEnumerate(directory.path(percentEncoded: false))
        }

        var filesByBasename: [String: [RawFile]] = [:]

        for case let url as URL in enumerator {
            try Task.checkCancellation()

            let values: URLResourceValues
            do {
                values = try url.resourceValues(forKeys: resourceKeys)
            } catch {
                warnings.append(
                    ScanWarning(
                        path: relativePath(for: url, under: directory),
                        message: error.localizedDescription
                    )
                )
                continue
            }

            if values.isSymbolicLink == true {
                if values.isDirectory == true {
                    enumerator.skipDescendants()
                }
                continue
            }

            guard values.isRegularFile == true else { continue }

            let filename = values.name ?? url.lastPathComponent
            let fileExtension = url.pathExtension.lowercased(with: FilenameNormalizer.matchingLocale)
            guard RawFile.supportedExtensions.contains(fileExtension) else { continue }
            guard let basename = FilenameNormalizer.normalizedBasename(from: filename) else { continue }

            let rawFile = RawFile(
                url: url,
                filename: filename,
                relativePath: relativePath(for: url, under: directory),
                fileSize: Int64(values.fileSize ?? 0),
                modificationDate: values.contentModificationDate
            )
            filesByBasename[basename, default: []].append(rawFile)
        }

        try Task.checkCancellation()

        for key in Array(filesByBasename.keys) {
            filesByBasename[key]?.sort { lhs, rhs in
                DeterministicOrdering.rawFiles(lhs, rhs)
            }
        }

        warnings.sort { lhs, rhs in
            if lhs.path == rhs.path {
                return DeterministicOrdering.paths(lhs.message, rhs.message)
            }
            return DeterministicOrdering.paths(lhs.path, rhs.path)
        }

        return RawFileIndex(filesByBasename: filesByBasename, warnings: warnings)
    }
}

private func relativePath(for url: URL, under directory: URL) -> String {
    let rootComponents = directory.standardizedFileURL.pathComponents
    let itemComponents = url.standardizedFileURL.pathComponents

    guard itemComponents.starts(with: rootComponents) else {
        return url.lastPathComponent
    }

    return itemComponents.dropFirst(rootComponents.count).joined(separator: "/")
}

