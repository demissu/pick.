import Foundation

struct FolderSelection: Equatable {
    let name: String
    let path: String

    init(url: URL) {
        name = url.lastPathComponent.isEmpty ? url.path : url.lastPathComponent
        path = url.path(percentEncoded: false)
    }
}

