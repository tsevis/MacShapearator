import XCTest
@testable import MacShapearator

@MainActor
final class ModelInstallTests: XCTestCase {
    private let candidate = SetupCandidateRecord(
        key: "llava", displayName: "LLaVA", recommendation: "", backend: "llamacpp",
        installed: false, approxGB: 5, defaultSelected: false, label: "LLaVA")

    /// A download is gigabytes; the only way out of one was to quit the app.
    func testADownloadCanBeCancelled() async throws {
        let bridge = ScriptedBridge("""
        printf 'PROGRESS\\t{"backend":"llamacpp","modelKey":"llava","phase":"download",'
        printf '"completed":1,"total":2,"fraction":0.5,"message":"Downloading"}\\n'
        exec sleep 30
        """)
        let model = ModelRuntimeViewModel(launch: bridge.launcher)
        model.install(candidate: candidate, settings: ExtractionSettings()) { _ in
            XCTFail("a cancelled download was reported as installed")
        }
        try await waitUntil("progress") { model.installProgress == 0.5 }

        model.cancelInstall()

        try await waitUntil("the download to stop") { !model.isInstalling }
        XCTAssertNil(model.lastError, "the user asked for this; it is not an error")
        XCTAssertEqual(model.statusMessage, "Download cancelled.")
    }
}
