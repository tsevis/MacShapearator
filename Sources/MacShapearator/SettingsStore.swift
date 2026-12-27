import Foundation
import AppKit

@MainActor
final class SettingsStore: ObservableObject {
    @Published var settings: ExtractionSettings {
        didSet { file.save(settings) }
    }

    private let file: SettingsFile

    convenience init() {
        self.init(file: SettingsFile(
            url: AppRuntime.applicationSupportDirectory().appendingPathComponent("settings.json")))
    }

    init(file store: SettingsFile) {
        file = store
        settings = Self.normalize(store.load() ?? ExtractionSettings())
        store.flush(on: NSApplication.willTerminateNotification)
    }

    /// Write immediately rather than waiting for the coalescing window.
    func save() {
        file.save(settings)
        file.flush()
    }

    static func normalize(_ settings: ExtractionSettings) -> ExtractionSettings {
        var normalized = settings
        if let bundledPython = AppRuntime.bundledPythonExecutableURL() {
            normalized.pythonPath = bundledPython.path
        } else {
            normalized.pythonPath = AppRuntime.defaultPythonPath(existing: normalized.pythonPath)
        }
        // Resolved afresh for every run, never stored: a checkout found while
        // running from source would otherwise be used by the installed app.
        if !normalized.backendRootChosen {
            normalized.backendRoot = ""
        }
        let fallback = ExtractionSettings()
        normalized.outputWidth = SettingLimits.repaired(
            normalized.outputWidth, in: SettingLimits.canvasSide, fallback: fallback.outputWidth)
        normalized.outputHeight = SettingLimits.repaired(
            normalized.outputHeight, in: SettingLimits.canvasSide, fallback: fallback.outputHeight)
        normalized.padding = SettingLimits.repaired(
            normalized.padding, in: SettingLimits.padding, fallback: fallback.padding)
        normalized.minArea = SettingLimits.repaired(
            normalized.minArea, in: SettingLimits.minArea, fallback: fallback.minArea)
        normalized.mergeGap = SettingLimits.repaired(
            normalized.mergeGap, in: SettingLimits.mergeGap, fallback: fallback.mergeGap)
        if normalized.localModelRoot.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            normalized.localModelRoot = AppRuntime.defaultLocalModelRoot()
        }
        return normalized
    }
}
