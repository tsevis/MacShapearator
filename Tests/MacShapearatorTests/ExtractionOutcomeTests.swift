import XCTest
@testable import MacShapearator

@MainActor
final class ExtractionOutcomeTests: XCTestCase {
    /// The engine exits cleanly, but its RESULT cannot be decoded: the window
    /// said "Extraction running..." until the app was quit.
    func testACleanExitWithoutAReadableResultIsReportedAsAFailure() {
        let model = ExtractionViewModel()
        model.state = .running
        model.handle(BridgeEvent(tag: "RESULT", data: Data(#"{"icons": 3}"#.utf8)))
        model.finish(BridgeOutcome(terminationStatus: 0, standardError: ""))

        guard case .failed = model.state else {
            return XCTFail("still \(model.state)")
        }
    }
}
