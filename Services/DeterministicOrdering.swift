import Foundation

enum DeterministicOrdering {
    static func paths(_ lhs: String, _ rhs: String) -> Bool {
        let foldedLeft = lhs.folding(
            options: [.caseInsensitive],
            locale: FilenameNormalizer.matchingLocale
        )
        let foldedRight = rhs.folding(
            options: [.caseInsensitive],
            locale: FilenameNormalizer.matchingLocale
        )

        if foldedLeft != foldedRight {
            return foldedLeft < foldedRight
        }
        return lhs < rhs
    }

    static func rawFiles(_ lhs: RawFile, _ rhs: RawFile) -> Bool {
        if lhs.relativePath != rhs.relativePath {
            return paths(lhs.relativePath, rhs.relativePath)
        }
        return lhs.url.absoluteString < rhs.url.absoluteString
    }
}

