import Foundation
import XCTest
@testable import pick

final class TransferReportFormatterTests: XCTestCase {
    func testAggregatesStatusesAndEscapesCSV() {
        let date = Date(timeIntervalSince1970: 0)
        let entries = [
            entry(order: 0, date: date, requested: "portrait,final.jpg", status: .copied, error: nil),
            entry(order: 1, date: date, requested: "quote\"name.jpg", status: .conflict, error: "Different\nfile")
        ]
        let report = TransferReport(
            operationDate: date,
            sourceDirectory: "/source",
            destinationDirectory: "/destination",
            entries: entries,
            wasCancelled: false
        )

        XCTAssertEqual(report.count(.copied), 1)
        XCTAssertEqual(report.count(.conflict), 1)

        let csv = TransferReportFormatter.csv(report)
        XCTAssertTrue(csv.contains("\"portrait,final.jpg\""))
        XCTAssertTrue(csv.contains("\"quote\"\"name.jpg\""))
        XCTAssertTrue(csv.contains("\"Different\nfile\""))
    }

    private func entry(
        order: Int,
        date: Date,
        requested: String,
        status: TransferItemStatus,
        error: String?
    ) -> TransferReportEntry {
        TransferReportEntry(
            order: order,
            operationDate: date,
            sourceDirectory: "/source",
            destinationDirectory: "/destination",
            requestedFilename: requested,
            matchedRawFilename: "RAW.CR3",
            relativeSourcePath: "DCIM/RAW.CR3",
            fileSize: 10,
            status: status,
            errorDescription: error
        )
    }
}

