import XCTest
@testable import MacShapearator

@MainActor
final class SettingsNormalizationTests: XCTestCase {
    /// Running from source once stored the checkout it had found, and the
    /// installed app then ran that working tree instead of its own engine.
    func testAnEnginePathNobodyChoseIsForgotten() {
        var stored = ExtractionSettings()
        stored.backendRoot = "/Users/example/shapearator"
        XCTAssertEqual(SettingsStore.normalize(stored).backendRoot, "")
    }

    func testAnEnginePathTheUserChoseIsKept() throws {
        var stored = ExtractionSettings()
        stored.backendRoot = "/Users/example/shapearator"
        stored.backendRootChosen = true
        let restored = try JSONDecoder().decode(
            ExtractionSettings.self, from: JSONEncoder().encode(stored))
        XCTAssertEqual(SettingsStore.normalize(restored).backendRoot, "/Users/example/shapearator")
    }

    /// The engine swaps an impossible size for 512 and only says so in a
    /// progress line that is gone at once, so the app must never send one.
    func testImpossibleSizesAreBroughtIntoRange() {
        var stored = ExtractionSettings()
        stored.outputWidth = 0
        stored.outputHeight = 1_000_000
        stored.minArea = 0
        let settings = SettingsStore.normalize(stored)
        // The size the engine used for it all along, not a 1-pixel canvas.
        XCTAssertEqual(settings.outputWidth, 512)
        XCTAssertEqual(settings.outputHeight, SettingLimits.canvasSide.upperBound)
        XCTAssertEqual(settings.minArea, 200)
    }
}
