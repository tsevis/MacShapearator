import Foundation
import AppKit

@MainActor
final class SettingsStore: ObservableObject {
    @Published var settings: ExtractionSettings {
        didSet { file.save(settings) }
    }

    private let file: SettingsFile

    init() {
        let store = SettingsFile(
            url: AppRuntime.applicationSupportDirectory().appendingPathComponent("settings.json"))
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
        normalized.outputWidth = normalized.outputWidth.clamped(to: SettingLimits.canvasSide)
        normalized.outputHeight = normalized.outputHeight.clamped(to: SettingLimits.canvasSide)
        normalized.padding = normalized.padding.clamped(to: SettingLimits.padding)
        normalized.minArea = normalized.minArea.clamped(to: SettingLimits.minArea)
        normalized.mergeGap = normalized.mergeGap.clamped(to: SettingLimits.mergeGap)
        if normalized.localModelRoot.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            normalized.localModelRoot = AppRuntime.defaultLocalModelRoot()
        }
        return normalized
    }
}
