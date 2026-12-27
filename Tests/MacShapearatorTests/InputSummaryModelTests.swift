import XCTest
@testable import MacShapearator

/// Counting a folder reads the disk, so it must not hold up the window.
@MainActor
final class InputSummaryModelTests: XCTestCase {
    func testTheFolderIsNotReadOnTheMainThread() async {
        let model = InputSummaryModel { _ in Thread.isMainThread ? "main" : "background" }
        await model.refresh(path: "/folder")
        XCTAssertEqual(model.text, "background")
    }

    /// A large folder answering late must not replace the count of the one
    /// chosen after it.
    func testALateAnswerDoesNotReplaceANewerOne() async {
        let model = InputSummaryModel { path in
            if path == "slow" { Thread.sleep(forTimeInterval: 0.2) }
            return path
        }
        let slow = Task { await model.refresh(path: "slow") }
        await Task.yield()
        await model.refresh(path: "quick")
        await slow.value
        XCTAssertEqual(model.text, "quick")
    }
}
