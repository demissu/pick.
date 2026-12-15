import CryptoKit
import Foundation

protocol FileDigesting: Sendable {
    func sha256(of url: URL) throws -> String
}

struct StreamingFileHasher: FileDigesting, Sendable {
    private let chunkSize = 1_048_576

    func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        var hasher = SHA256()
        while let data = try handle.read(upToCount: chunkSize), !data.isEmpty {
            try Task.checkCancellation()
            hasher.update(data: data)
        }

        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

