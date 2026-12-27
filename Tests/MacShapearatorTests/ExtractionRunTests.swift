import XCTest
@testable import MacShapearator

/// Whole runs against a scripted child process: the moments where the user
/// acts while the engine is still on its way out.
@MainActor
final class ExtractionRunTests: XCTestCase {
    private var folder: URL!
    private var store: SettingsStore!

    override func setUp() async throws {
        folder = try temporaryFolder()
        let sheet = folder.appendingPathComponent("sheet.png")
        try Data("x".utf8).write(to: sheet)
        // Its own file: the default store is the one the installed app uses.
        store = SettingsStore(file: SettingsFile(url: folder.appendingPathComponent("settings.json")))
        store.settings.lastInputPath = sheet.path
        store.settings.lastOutputDir = folder.appendingPathComponent("out").path
    }

    private var gate: URL { folder.appendingPathComponent("gate") }

    /// Reports an unreachable model, then stays alive until the gate opens.
    private var modelNotReady: String {
        """
        printf 'ERROR\\t{"kind":"preflight","message":"no model","recoverable":true}\\n'
        while [ ! -e '\(gate.path)' ]; do sleep 0.02; done
        exit 2
        """
    }

    private func openGate() throws {
        try Data().write(to: gate)
    }

    /// The prompt appears on the ERROR line, before the process has exited.
    /// Answering it that quickly used to do nothing at all.
    func testExportWithGenericNamesIsNotLostWhileTheFirstRunIsClosing() async throws {
        let bridge = ScriptedBridge(modelNotReady, "exit 0")
        let model = ExtractionViewModel(launch: bridge.launcher)
        model.runExtraction(settingsStore: store, formats: ["png"])
        try await waitUntil("the prompt") { model.pendingUnnamedPrompt != nil }
        XCTAssertTrue(model.isRunning)

        model.retryAllowingUnnamed()
        model.dismissUnnamedPrompt()  // the alert closing, which SwiftUI also reports
        try openGate()

        try await waitUntil("the second run") { bridge.launches.count == 2 }
        XCTAssertTrue(bridge.launches[1].contains("--allow-unnamed"))
        try await waitUntil("the end") { !model.isRunning }
    }

    /// Declining it that quickly showed "Extraction failed with status 2".
    func testDecliningTheOfferIsNotReportedAsAFailure() async throws {
        let bridge = ScriptedBridge(modelNotReady)
        let model = ExtractionViewModel(launch: bridge.launcher)
        model.runExtraction(settingsStore: store, formats: ["png"])
        try await waitUntil("the prompt") { model.pendingUnnamedPrompt != nil }

        model.dismissUnnamedPrompt()
        try openGate()
        try await waitUntil("the end") { !model.isRunning }

        guard case .idle = model.state else { return XCTFail("\(model.state)") }
    }

    // MARK: - Previews

    private func previewFolder(of bridge: ScriptedBridge) throws -> String {
        let arguments = try XCTUnwrap(bridge.launches.first)
        let flag = try XCTUnwrap(arguments.firstIndex(of: "--preview-dir"))
        return arguments[flag + 1]
    }

    func testQuittingStopsTheRunAndRemovesItsPreviews() async throws {
        let bridge = ScriptedBridge("exec sleep 30")
        let center = NotificationCenter()
        let model = ExtractionViewModel(launch: bridge.launcher, notifications: center)
        model.runExtraction(settingsStore: store, formats: ["png"])
        try await waitUntil("the launch") { !bridge.sessions.isEmpty }
        let previews = try previewFolder(of: bridge)
        XCTAssertTrue(FileManager.default.fileExists(atPath: previews))

        center.post(name: NSApplication.willTerminateNotification, object: nil)

        XCTAssertFalse(FileManager.default.fileExists(atPath: previews))
        try await waitUntil("the engine to stop") { !model.isRunning }
    }

    func testClosingTheWindowRemovesItsPreviews() async throws {
        let bridge = ScriptedBridge("exit 0")
        var model: ExtractionViewModel? = ExtractionViewModel(launch: bridge.launcher)
        model?.runExtraction(settingsStore: store, formats: ["png"])
        try await waitUntil("the end") { model?.isRunning == false }
        let previews = try previewFolder(of: bridge)
        XCTAssertTrue(FileManager.default.fileExists(atPath: previews))

        model = nil

        try await waitUntil("the previews to go") { !FileManager.default.fileExists(atPath: previews) }
    }
}
