import Foundation

struct RawFile: Equatable, Hashable, Sendable {
    static let supportedExtensions: Set<String> = [
        "arw", "cr2", "cr3", "nef", "nrw", "raf", "dng", "orf", "rw2",
        "pef", "srw", "rwl", "3fr", "fff", "iiq"
    ]

    let url: URL
    let filename: String
    let relativePath: String
    let fileSize: Int64
    let modificationDate: Date?

    init(
        url: URL,
        filename: String,
        relativePath: String,
        fileSize: Int64,
        modificationDate: Date? = nil
    ) {
        self.url = url
        self.filename = filename
        self.relativePath = relativePath
        self.fileSize = fileSize
        self.modificationDate = modificationDate
    }
}

struct ScanWarning: Equatable, Hashable, Sendable, Identifiable {
    var id: String { path + "\u{0}" + message }

    let path: String
    let message: String
}

struct RawFileIndex: Equatable, Sendable {
    let filesByBasename: [String: [RawFile]]
    let warnings: [ScanWarning]

    static let empty = RawFileIndex(filesByBasename: [:], warnings: [])
}

