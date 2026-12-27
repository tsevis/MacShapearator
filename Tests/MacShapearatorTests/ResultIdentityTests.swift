import XCTest
@testable import MacShapearator

/// A PSD-only run writes one file per sheet, so its icons carry no outputs.
final class ResultIdentityTests: XCTestCase {
    private func icon(sheet: String) throws -> ExtractedIconRecord {
        let json = """
        {"index": 1, "stem": "icon_001", "outputs": {}, "canvasSize": [512, 512],
         "sourceSize": [10, 10], "sourceBounds": [0, 0, 10, 10],
         "metadataPath": "/out/\(sheet)/metadata/icon_001.json"}
        """
        return try JSONDecoder().decode(ExtractedIconRecord.self, from: Data(json.utf8))
    }

    func testPsdOnlyIconsFromDifferentSheetsStayDistinct() throws {
        XCTAssertNotEqual(try icon(sheet: "a").id, try icon(sheet: "b").id)
    }

    func testAPsdOnlyIconStillNamesItsSheet() throws {
        XCTAssertEqual(try icon(sheet: "a").sheetFolder, "a")
    }
}
