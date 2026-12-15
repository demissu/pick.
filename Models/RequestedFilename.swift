import Foundation

struct RequestedFilename: Equatable, Hashable, Sendable {
    let original: String
    let normalizedBasename: String
}

