import Foundation
import XCTest
@testable import pick

final class TransferPlannerTests: XCTestCase {
    func testPlansResolvedAmbiguousCandidateAndExcludesMissing() async throws {
        let fixture = try TransferFixture()
        defer { fixture.remove() }
        let first = try fixture.raw("A/IMG_0001.CR3", bytes: [1, 2])
        let second = try fixture.raw("B/IMG_0001.NEF", bytes: [3, 4, 5])
        let ambiguous = match("IMG_0001.jpg", status: .ambiguous, candidates: [first, second])
        let missing = match("MISSING.jpg", status: .missing, candidates: [])

        let plan = try await TransferPlanner(capacityProvider: FixedCapacity(value: .max)).plan(
            results: [ambiguous, missing],
            resolutions: [ambiguous.id: second.url],
            sourceDirectory: fixture.source,
            destinationDirectory: fixture.destination
        )

        XCTAssertEqual(plan.items.map(\.source.url), [second.url])
        XCTAssertEqual(plan.missingCount, 1)
        XCTAssertEqual(plan.unresolvedCount, 0)
    }

    func testRejectsDestinationInsideSourceAndSourceIdentity() async throws {
        let fixture = try TransferFixture()
        defer { fixture.remove() }
        let raw = try fixture.raw("IMG_0001.ARW", bytes: [1])
        let result = match("IMG_0001.jpg", status: .matched, candidates: [raw])
        let nested = fixture.source.appending(path: "output", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)

        await XCTAssertThrowsTransferError(.destinationInsideSource) {
            try await TransferPlanner().plan(
                results: [result], resolutions: [:],
                sourceDirectory: fixture.source, destinationDirectory: nested
            )
        }
        await XCTAssertThrowsTransferError(.sameSourceAndDestination) {
            try await TransferPlanner().plan(
                results: [result], resolutions: [:],
                sourceDirectory: fixture.source, destinationDirectory: fixture.source
            )
        }
    }

    func testDetectsIdenticalAndConflictingDestinationFiles() async throws {
        let fixture = try TransferFixture()
        defer { fixture.remove() }
        let identical = try fixture.raw("IDENTICAL.CR3", bytes: [1, 2, 3])
        let conflict = try fixture.raw("CONFLICT.NEF", bytes: [4, 5, 6])
        try Data([1, 2, 3]).write(to: fixture.destination.appending(path: identical.filename))
        try Data([9, 9, 9]).write(to: fixture.destination.appending(path: conflict.filename))

        let plan = try await TransferPlanner(capacityProvider: FixedCapacity(value: .max)).plan(
            results: [
                match("IDENTICAL.jpg", status: .matched, candidates: [identical]),
                match("CONFLICT.jpg", status: .matched, candidates: [conflict])
            ],
            resolutions: [:],
            sourceDirectory: fixture.source,
            destinationDirectory: fixture.destination
        )

        XCTAssertEqual(plan.preliminaryEntries.map(\.status), [.alreadyPresent, .conflict])
        XCTAssertTrue(plan.items.isEmpty)
    }

    func testMissingAndModifiedSourcesAreFailedDuringPlanning() async throws {
        let fixture = try TransferFixture()
        defer { fixture.remove() }
        let modified = try fixture.raw("MODIFIED.RAF", bytes: [1, 2])
        let missing = RawFile(
            url: fixture.source.appending(path: "MISSING.RAF"),
            filename: "MISSING.RAF",
            relativePath: "MISSING.RAF",
            fileSize: 2,
            modificationDate: Date()
        )
        try Data([1, 2, 3]).write(to: modified.url)

        let plan = try await TransferPlanner(capacityProvider: FixedCapacity(value: .max)).plan(
            results: [
                match("MODIFIED.jpg", status: .matched, candidates: [modified]),
                match("MISSING.jpg", status: .matched, candidates: [missing])
            ],
            resolutions: [:],
            sourceDirectory: fixture.source,
            destinationDirectory: fixture.destination
        )

        XCTAssertEqual(plan.preliminaryEntries.map(\.status), [.failed, .failed])
        XCTAssertTrue(plan.items.isEmpty)
    }

    func testRejectsInsufficientCapacityFromInjectedProvider() async throws {
        let fixture = try TransferFixture()
        defer { fixture.remove() }
        let raw = try fixture.raw("LARGE.DNG", bytes: [1, 2, 3, 4])

        do {
            _ = try await TransferPlanner(capacityProvider: FixedCapacity(value: 3)).plan(
                results: [match("LARGE.jpg", status: .matched, candidates: [raw])],
                resolutions: [:],
                sourceDirectory: fixture.source,
                destinationDirectory: fixture.destination
            )
            XCTFail("Expected insufficient capacity.")
        } catch let error as TransferPlanningError {
            XCTAssertEqual(error, .insufficientCapacity(required: 4, available: 3))
        }
    }
}

private struct FixedCapacity: DiskCapacityProviding {
    let value: Int64
    func availableCapacity(at directory: URL) throws -> Int64 { value }
}

private func XCTAssertThrowsTransferError(
    _ expected: TransferPlanningError,
    operation: () async throws -> Void
) async {
    do {
        try await operation()
        XCTFail("Expected \(expected)")
    } catch let error as TransferPlanningError {
        XCTAssertEqual(error, expected)
    } catch {
        XCTFail("Unexpected error: \(error)")
    }
}

private func match(
    _ request: String,
    status: MatchStatus,
    candidates: [RawFile]
) -> MatchingResult {
    MatchingResult(
        request: RequestedFilename(
            original: request,
            normalizedBasename: FilenameNormalizer.normalizedBasename(from: request)!
        ),
        status: status,
        candidates: candidates
    )
}

final class TransferFixture {
    let root: URL
    let source: URL
    let destination: URL

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appending(path: "pick-transfer-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        source = root.appending(path: "source", directoryHint: .isDirectory)
        destination = root.appending(path: "destination", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
    }

    func raw(_ relativePath: String, bytes: [UInt8]) throws -> RawFile {
        let url = source.appending(path: relativePath)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(bytes).write(to: url)
        let values = try url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        return RawFile(
            url: url,
            filename: url.lastPathComponent,
            relativePath: relativePath,
            fileSize: Int64(values.fileSize ?? 0),
            modificationDate: values.contentModificationDate
        )
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }
}

