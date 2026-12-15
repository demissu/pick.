import Foundation
import XCTest
@testable import pick

final class RawDirectoryScannerTests: XCTestCase {
    func testScansNestedDCIMAndIgnoresUnsupportedAndHiddenFiles() async throws {
        let fixture = try TemporaryDirectory()
        defer { fixture.remove() }

        try fixture.write("DCIM/100APPLE/IMG_0001.CR3", bytes: 11)
        try fixture.write("DCIM/101APPLE/IMG_0002.nef", bytes: 17)
        try fixture.write("DCIM/101APPLE/preview.jpg", bytes: 3)
        try fixture.write(".hidden/IMG_0003.ARW", bytes: 5)

        let index = try await RawDirectoryScanner().scan(directory: fixture.url)

        XCTAssertEqual(Set(index.filesByBasename.keys), ["img_0001", "img_0002"])
        XCTAssertEqual(
            index.filesByBasename["img_0001"]?.first?.relativePath,
            "DCIM/100APPLE/IMG_0001.CR3"
        )
        XCTAssertEqual(index.filesByBasename["img_0002"]?.first?.fileSize, 17)
    }

    func testExcludesSymbolicLinksToFilesAndDirectories() async throws {
        let fixture = try TemporaryDirectory()
        defer { fixture.remove() }

        let original = try fixture.write("original/REAL.RAF", bytes: 7)
        let linkedFile = fixture.url.appending(path: "LINKED.RAF")
        let linkedDirectory = fixture.url.appending(path: "linked-folder")
        try FileManager.default.createSymbolicLink(at: linkedFile, withDestinationURL: original)
        try FileManager.default.createSymbolicLink(
            at: linkedDirectory,
            withDestinationURL: fixture.url.appending(path: "original")
        )

        let index = try await RawDirectoryScanner().scan(directory: fixture.url)
        let allFiles = index.filesByBasename.values.flatMap { $0 }

        XCTAssertEqual(allFiles.map(\.relativePath), ["original/REAL.RAF"])
    }

    func testScannerHonorsCancellation() async throws {
        let fixture = try TemporaryDirectory()
        defer { fixture.remove() }
        try fixture.write("DCIM/IMG_0001.ARW", bytes: 1)

        let task = Task {
            try await RawDirectoryScanner().scan(directory: fixture.url)
        }
        task.cancel()

        do {
            _ = try await task.value
            XCTFail("A cancelled scan must not publish an index.")
        } catch is CancellationError {
            // Expected cooperative cancellation.
        }
    }
}

private final class TemporaryDirectory {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appending(path: "pick-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    @discardableResult
    func write(_ relativePath: String, bytes: Int) throws -> URL {
        let fileURL = url.appending(path: relativePath)
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(repeating: 0xA5, count: bytes).write(to: fileURL)
        return fileURL
    }

    func remove() {
        try? FileManager.default.removeItem(at: url)
    }
}

