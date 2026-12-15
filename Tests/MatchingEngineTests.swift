import XCTest
@testable import pick

final class MatchingEngineTests: XCTestCase {
    private let engine = MatchingEngine()

    func testMatchesJPEGToRAWCaseInsensitivelyAndWithoutExtension() throws {
        let raw = makeRaw("IMG_0001.ArW", size: 128)
        let index = makeIndex([raw])
        let requests = FilenameInputParser.requests(
            from: "img_0001.jpeg\nIMG_0001\nÅngström.JPG"
        )

        let unicodeRaw = makeRaw("ångström.NEF", size: 256)
        let output = try engine.match(requests: requests, index: makeIndex([raw, unicodeRaw]))

        XCTAssertEqual(output.results.map(\.status), [.matched, .matched])
        XCTAssertEqual(output.results[0].matchedFile?.filename, "IMG_0001.ArW")
        XCTAssertEqual(output.results[1].matchedFile?.filename, "ångström.NEF")
        XCTAssertEqual(output.totalMatchedFileSize, 384)
        XCTAssertEqual(index.filesByBasename.count, 1)
    }

    func testMissingAmbiguousAndExactMatchingWithoutFalsePositives() throws {
        let exact = makeRaw("IMG_001.CR3", path: "DCIM/100/IMG_001.CR3")
        let similar = makeRaw("IMG_001-edit.CR3", path: "DCIM/100/IMG_001-edit.CR3")
        let duplicate = makeRaw("IMG_001.NEF", path: "DCIM/101/IMG_001.NEF")
        let index = makeIndex([exact, similar, duplicate])
        let requests = FilenameInputParser.requests(from: "IMG_001.jpg\nIMG_01.jpg\nIMG_001-edit.jpg")

        let output = try engine.match(requests: requests, index: index)

        XCTAssertEqual(output.results.map(\.status), [.ambiguous, .missing, .matched])
        XCTAssertEqual(output.results[0].candidates.map(\.relativePath), [
            "DCIM/100/IMG_001.CR3",
            "DCIM/101/IMG_001.NEF"
        ])
        XCTAssertNil(output.results[0].matchedFile)
        XCTAssertEqual(output.matchedCount, 1)
        XCTAssertEqual(output.missingCount, 1)
        XCTAssertEqual(output.ambiguousCount, 1)
    }

    func testEmptyRequestsProduceEmptyOutput() throws {
        let output = try engine.match(requests: [], index: .empty)

        XCTAssertTrue(output.results.isEmpty)
        XCTAssertEqual(output.totalMatchedFileSize, 0)
    }

    func testDuplicateRequestsProduceOneResultInOriginalOrder() throws {
        let requests = [
            RequestedFilename(original: "B.jpg", normalizedBasename: "b"),
            RequestedFilename(original: "A.jpg", normalizedBasename: "a"),
            RequestedFilename(original: "b.JPG", normalizedBasename: "b")
        ]

        let output = try engine.match(requests: requests, index: .empty)

        XCTAssertEqual(output.results.map(\.request.original), ["B.jpg", "A.jpg"])
    }

    private func makeIndex(_ files: [RawFile]) -> RawFileIndex {
        let grouped = Dictionary(grouping: files) { file in
            FilenameNormalizer.normalizedBasename(from: file.filename)!
        }
        return RawFileIndex(
            filesByBasename: grouped.mapValues { $0.sorted { $0.relativePath < $1.relativePath } },
            warnings: []
        )
    }

    private func makeRaw(
        _ filename: String,
        path: String? = nil,
        size: Int64 = 0
    ) -> RawFile {
        RawFile(
            url: URL(fileURLWithPath: "/fixtures/\(path ?? filename)"),
            filename: filename,
            relativePath: path ?? filename,
            fileSize: size
        )
    }
}

