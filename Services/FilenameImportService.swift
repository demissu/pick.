import Foundation

enum FilenameImportService {
    enum ImportError: Error {
        case unreadableText
    }

    static func readText(from url: URL) throws -> String {
        let access = SecurityScopedResource(url: url)
        _ = access

        let data = try Data(contentsOf: url, options: [.mappedIfSafe])

        if let text = String(data: data, encoding: .utf8) {
            return text
        }

        if let text = String(data: data, encoding: .utf16) {
            return text
        }

        throw ImportError.unreadableText
    }
}

