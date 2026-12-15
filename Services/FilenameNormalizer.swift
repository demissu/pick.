import Foundation

enum FilenameNormalizer {
    static let matchingLocale = Locale(identifier: "en_US_POSIX")

    private static let removableExtensions = RawFile.supportedExtensions.union([
        "jpg", "jpeg", "jpe"
    ])

    static func normalizedBasename(from filename: String) -> String? {
        let trimmed = filename.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let pathExtension = (trimmed as NSString).pathExtension
        let basename: String

        if removableExtensions.contains(pathExtension.lowercased(with: matchingLocale)) {
            basename = (trimmed as NSString).deletingPathExtension
        } else {
            basename = trimmed
        }

        let normalized = basename
            .precomposedStringWithCanonicalMapping
            .folding(options: [.caseInsensitive], locale: matchingLocale)

        return normalized.isEmpty ? nil : normalized
    }
}

