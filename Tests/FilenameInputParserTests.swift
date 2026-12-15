import XCTest
@testable import pick

final class FilenameInputParserTests: XCTestCase {
    func testParsesNewlineAndCommaSeparatedInput() {
        let input = "IMG_0001.jpg\nIMG_0002.jpg, IMG_0003.jpeg"

        XCTAssertEqual(
            FilenameInputParser.uniqueFilenames(from: input),
            ["IMG_0001.jpg", "IMG_0002.jpg", "IMG_0003.jpeg"]
        )
    }

    func testKeepsCommaInsideQuotedCSVValue() {
        let input = "\"portrait,final.jpg\",IMG_0002.jpg"

        XCTAssertEqual(
            FilenameInputParser.uniqueFilenames(from: input),
            ["portrait,final.jpg", "IMG_0002.jpg"]
        )
    }

    func testParsesSemicolonTabAndWindowsLineEndings() {
        let input = "IMG_0001.jpg;IMG_0002.jpg\tIMG_0003.jpg\r\nIMG_0004.jpg"

        XCTAssertEqual(
            FilenameInputParser.uniqueFilenames(from: input),
            ["IMG_0001.jpg", "IMG_0002.jpg", "IMG_0003.jpg", "IMG_0004.jpg"]
        )
    }

    func testRemovesOnlySupportedExtensionsAndDeduplicatesBasenames() {
        let input = "IMG_0001.JPG\nimg_0001\nIMG_0002.unknown"
        let requests = FilenameInputParser.requests(from: input)

        XCTAssertEqual(requests.map(\.original), ["IMG_0001.JPG", "IMG_0002.unknown"])
        XCTAssertEqual(requests.map(\.normalizedBasename), ["img_0001", "img_0002.unknown"])
    }

    func testReadsFilenameColumnFromQuotedCSVWithBOM() {
        let input = "\u{FEFF}rating,filename,notes\r\n5,\"portrait,final.jpg\",selected\r\n4,Ångström.JPG,selected"

        XCTAssertEqual(
            FilenameInputParser.uniqueFilenames(from: input),
            ["portrait,final.jpg", "Ångström.JPG"]
        )
    }

    func testEmptyInputProducesNoRequests() {
        XCTAssertTrue(FilenameInputParser.requests(from: " \r\n\t").isEmpty)
    }

    func testMergeAddsSeparatorWithoutDiscardingExistingInput() {
        XCTAssertEqual(
            FilenameInputParser.merging("IMG_0001.jpg", with: "IMG_0002.jpg"),
            "IMG_0001.jpg\nIMG_0002.jpg"
        )
    }
}


