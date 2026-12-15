import Foundation
import XCTest
@testable import pick

@MainActor
final class AppStateTests: XCTestCase {
    func testInitialMatchingSummaryIsUnavailable() {
        let state = AppState()

        XCTAssertEqual(state.summary, .unavailable)
        XCTAssertEqual(state.summary.displayValue(for: state.summary.matched), "–")
        XCTAssertEqual(state.summary.displayValue(for: state.summary.missing), "–")
        XCTAssertEqual(state.summary.displayValue(for: state.summary.total), "–")
    }

    func testFilenameCountReflectsUniqueCaseInsensitiveNames() {
        let state = AppState()
        state.filenameText = "IMG_0001.JPG\nimg_0001.jpg\nIMG_0002.jpeg"

        XCTAssertEqual(state.uniqueFilenameCount, 2)
    }

    func testClearFilenamesResetsInput() {
        let state = AppState()
        state.filenameText = "IMG_0001.jpg"

        state.clearFilenames()

        XCTAssertEqual(state.filenameText, "")
        XCTAssertEqual(state.uniqueFilenameCount, 0)
    }

    func testCancellationLeavesNoResults() async throws {
        let source = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: source) }
        let state = AppState(scanner: SuspendingScanner())
        state.setSourceFolder(source)
        state.filenameText = "IMG_0001.jpg"

        state.startMatching()
        await Task.yield()
        state.cancelMatching()

        XCTAssertEqual(state.phase, .cancelled)
        XCTAssertTrue(state.matchingResults.isEmpty)
        XCTAssertEqual(state.summary, .unavailable)
    }

    func testInputChangeInvalidatesCompletedResults() async throws {
        let source = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: source) }
        let raw = RawFile(
            url: source.appending(path: "IMG_0001.CR3"),
            filename: "IMG_0001.CR3",
            relativePath: "IMG_0001.CR3",
            fileSize: 10
        )
        let index = RawFileIndex(filesByBasename: ["img_0001": [raw]], warnings: [])
        let state = AppState(scanner: ImmediateScanner(index: index))
        state.setSourceFolder(source)
        state.filenameText = "IMG_0001.jpg"

        state.startMatching()
        await waitForCompletion(of: state)
        XCTAssertEqual(state.phase, .completed)

        state.filenameText = "IMG_0002.jpg"

        XCTAssertEqual(state.phase, .idle)
        XCTAssertTrue(state.matchingResults.isEmpty)
        XCTAssertEqual(state.summary, .unavailable)
    }

    func testOutdatedTaskCannotPublishAfterInputChange() async throws {
        let source = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: source) }
        let state = AppState(scanner: CancellationIgnoringScanner())
        state.setSourceFolder(source)
        state.filenameText = "OLD.jpg"

        state.startMatching()
        state.filenameText = "NEW.jpg"
        try await Task.sleep(for: .milliseconds(80))

        XCTAssertEqual(state.phase, .idle)
        XCTAssertTrue(state.matchingResults.isEmpty)
    }

    func testAmbiguousResolutionUpdatesCountsAndSizeAndCanBeCleared() async throws {
        let source = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: source) }
        let first = RawFile(
            url: source.appending(path: "A/IMG_0001.CR3"),
            filename: "IMG_0001.CR3",
            relativePath: "A/IMG_0001.CR3",
            fileSize: 10
        )
        let second = RawFile(
            url: source.appending(path: "B/IMG_0001.NEF"),
            filename: "IMG_0001.NEF",
            relativePath: "B/IMG_0001.NEF",
            fileSize: 20
        )
        let index = RawFileIndex(filesByBasename: ["img_0001": [first, second]], warnings: [])
        let state = AppState(scanner: ImmediateScanner(index: index))
        state.setSourceFolder(source)
        state.filenameText = "IMG_0001.jpg"
        state.startMatching()
        await waitForCompletion(of: state)

        state.selectAmbiguousCandidate(resultID: "img_0001", candidateURL: second.url)

        XCTAssertEqual(state.summary.matched, 1)
        XCTAssertEqual(state.summary.ambiguous, 0)
        XCTAssertEqual(state.totalMatchedFileSize, 20)

        state.clearAmbiguousResolution(resultID: "img_0001")
        XCTAssertEqual(state.summary.matched, 0)
        XCTAssertEqual(state.summary.ambiguous, 1)
        XCTAssertEqual(state.totalMatchedFileSize, 0)
    }

    func testCancelledStalePlanningCannotPublishAPlan() async throws {
        let source = try makeTemporaryDirectory()
        let destination = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: source)
            try? FileManager.default.removeItem(at: destination)
        }
        let raw = RawFile(
            url: source.appending(path: "IMG_0001.CR3"),
            filename: "IMG_0001.CR3",
            relativePath: "IMG_0001.CR3",
            fileSize: 1
        )
        let index = RawFileIndex(filesByBasename: ["img_0001": [raw]], warnings: [])
        let state = AppState(
            scanner: ImmediateScanner(index: index),
            transferPlanner: CancellationIgnoringPlanner()
        )
        state.setSourceFolder(source)
        state.setDestinationFolder(destination)
        state.filenameText = "IMG_0001.jpg"
        state.startMatching()
        await waitForCompletion(of: state)

        state.prepareTransfer()
        state.cancelTransfer()
        try await Task.sleep(for: .milliseconds(80))

        XCTAssertEqual(state.transferState, .idle)
        XCTAssertNil(state.pendingTransferPlan)
        XCTAssertNil(state.transferReport)
    }

    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "pick-state-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func waitForCompletion(of state: AppState) async {
        for _ in 0..<100 where state.phase.isRunning {
            await Task.yield()
        }
    }
}

private struct ImmediateScanner: RawDirectoryScanning {
    let index: RawFileIndex

    func scan(directory: URL) async throws -> RawFileIndex {
        index
    }
}

private struct SuspendingScanner: RawDirectoryScanning {
    func scan(directory: URL) async throws -> RawFileIndex {
        try await Task.sleep(for: .seconds(30))
        return .empty
    }
}

private struct CancellationIgnoringScanner: RawDirectoryScanning {
    func scan(directory: URL) async throws -> RawFileIndex {
        try? await Task.sleep(for: .milliseconds(40))
        return .empty
    }
}

private struct CancellationIgnoringPlanner: TransferPlanning {
    func plan(
        results: [MatchingResult],
        resolutions: [String: URL],
        sourceDirectory: URL,
        destinationDirectory: URL
    ) async throws -> TransferPlan {
        try? await Task.sleep(for: .milliseconds(40))
        return TransferPlan(
            id: UUID(),
            operationDate: Date(),
            sourceDirectory: sourceDirectory,
            destinationDirectory: destinationDirectory,
            items: [],
            preliminaryEntries: []
        )
    }
}

