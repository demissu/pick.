import Foundation

enum FileSystemValidation {
    static func isDirectory(_ url: URL) -> Bool {
        guard url.isFileURL else { return false }

        do {
            return try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true
        } catch {
            return false
        }
    }
}

