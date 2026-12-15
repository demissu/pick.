import Foundation
import XCTest
@testable import pick

final class FileTransferServiceTests: XCTestCase {
    func testCopiesAndVerifiesWhilePreservingSourceFilenameDateAndContents() async throws {
        let fixture = try TransferFixture()
        defer { fixture.remove() }
        let bytes: [UInt8] = [0, 1, 2, 3, 4, 5]
        let raw = try fixture.raw("nested/PHOTO.CR3", bytes: bytes)
        let sourceDate = raw.modificationDate
        let report = await FileTransferService().transfer(plan: plan(raw, fixture: fixture)) { _ in }
        let destination = fixture.destination.appending(path: "PHOTO.CR3")

        XCTAssertEqual(report.count(.copied), 1)
        XCTAssertEqual(try Data(contentsOf: destination), Data(bytes))
        XCTAssertEqual(try Data(contentsOf: raw.url), Data(bytes))
        let destinationDate = try XCTUnwrap(
            destination.resourceValues(
                forKeys: [.contentModificationDateKey]
            ).contentModificationDate
        )
        let expectedDate = try XCTUnwrap(sourceDate)

        let delta = abs(
            destinationDate.timeIntervalSince(expectedDate)
        )

        print("TIMESTAMP DELTA: \(delta) seconds")

        XCTAssertEqual(
            destinationDate.timeIntervalSince1970,
            expectedDate.timeIntervalSince1970,
            accuracy: 0.000001
        )
    }

    func testDestinationCollisionDuringCopyIsNotOverwrittenAndCleansStaging() async throws {
        let fixture = try TransferFixture()
        defer { fixture.remove() }
        let raw = try fixture.raw("COLLISION.ARW", bytes: [1, 2, 3])
        let destination = fixture.destination.appending(path: raw.filename)
        let service = FileTransferService(beforePublish: { _ in
            try Data([9, 9, 9]).write(to: destination)
        })

        let report = await service.transfer(plan: plan(raw, fixture: fixture)) { _ in }

        XCTAssertEqual(report.count(.conflict), 1)
        XCTAssertEqual(try Data(contentsOf: destination), Data([9, 9, 9]))
        XCTAssertTrue(try stagingFiles(in: fixture.destination).isEmpty)
    }

    func testVerificationFailureDoesNotPublishAndCleansStaging() async throws {
        let fixture = try TransferFixture()
        defer { fixture.remove() }
        let raw = try fixture.raw("VERIFY.NEF", bytes: [1, 2, 3])
        let service = FileTransferService(hasher: IncorrectHasher())

        let report = await service.transfer(plan: plan(raw, fixture: fixture)) { _ in }

        XCTAssertEqual(report.count(.failed), 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.destination.appending(path: raw.filename).path))
        XCTAssertTrue(try stagingFiles(in: fixture.destination).isEmpty)
    }

    func testPartialFailurePreservesCompletedCopies() async throws {
        let fixture = try TransferFixture()
        defer { fixture.remove() }
        let first = try fixture.raw("FIRST.RAF", bytes: [1])
        let second = try fixture.raw("SECOND.RAF", bytes: [2])
        let service = FileTransferService(beforePublish: { item in
            if item.source.filename == "SECOND.RAF" { throw SyntheticFailure() }
        })

        let report = await service.transfer(plan: plan([first, second], fixture: fixture)) { _ in }

        XCTAssertEqual(report.count(.copied), 1)
        XCTAssertEqual(report.count(.failed), 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: fixture.destination.appending(path: "FIRST.RAF").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.destination.appending(path: "SECOND.RAF").path))
        XCTAssertTrue(try stagingFiles(in: fixture.destination).isEmpty)
    }

    func testCancellationReturnsNotProcessedEntries() async throws {
        let fixture = try TransferFixture()
        defer { fixture.remove() }
        let raw = try fixture.raw("CANCEL.IIQ", bytes: Array(repeating: 7, count: 8_000_000))
        let task = Task {
            await FileTransferService().transfer(plan: plan(raw, fixture: fixture)) { _ in }
        }
        task.cancel()

        let report = await task.value

        XCTAssertTrue(report.wasCancelled)
        XCTAssertEqual(report.count(.cancelledNotProcessed), 1)
        XCTAssertTrue(try stagingFiles(in: fixture.destination).isEmpty)
    }

    private func stagingFiles(in directory: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix(".pick-") }
    }

    private func plan(_ raw: RawFile, fixture: TransferFixture) -> TransferPlan {
        plan([raw], fixture: fixture)
    }

    private func plan(_ raws: [RawFile], fixture: TransferFixture) -> TransferPlan {
        let date = Date()
        return TransferPlan(
            id: UUID(),
            operationDate: date,
            sourceDirectory: fixture.source,
            destinationDirectory: fixture.destination,
            items: raws.enumerated().map { order, raw in
                TransferPlanItem(
                    order: order,
                    request: RequestedFilename(
                        original: "\((raw.filename as NSString).deletingPathExtension).jpg",
                        normalizedBasename: FilenameNormalizer.normalizedBasename(from: raw.filename)!
                    ),
                    source: raw,
                    destinationURL: fixture.destination.appending(path: raw.filename)
                )
            },
            preliminaryEntries: []
        )
    }
}

private struct IncorrectHasher: FileDigesting {
    func sha256(of url: URL) throws -> String { "incorrect" }
}

private struct SyntheticFailure: LocalizedError {
    var errorDescription: String? { "Synthetic publication failure." }
}

