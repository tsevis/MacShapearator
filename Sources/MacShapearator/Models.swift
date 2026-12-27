import Foundation

struct ExtractionSettings: Codable, Equatable {
    /// Empty means "use whatever ships in the app bundle"; AppRuntime resolves it.
    /// Never default to a developer's checkout -- the app must run on any Mac.
    var backendRoot: String = ""
    /// Whether `backendRoot` was typed by the user. A path the app found by
    /// itself must not outlive the run that found it.
    var backendRootChosen: Bool = false
    var pythonPath: String = ""
    var provider: String = "geometry"
    var ollamaURL: String = "http://127.0.0.1:11434"
    var ollamaModel: String = "qwen2.5vl:3b"
    var llamacppURL: String = "http://127.0.0.1:8080"
    var llamacppModel: String = ""
    /// Where downloaded llama.cpp GGUF weights live.
    var modelsRoot: String = AppRuntime.defaultLocalModelRoot()
    var localModelRoot: String = AppRuntime.defaultLocalModelRoot()
    var localModelName: String = ""
    var semanticNaming: Bool = false
    var defaultFormats: [String] = ["png", "svg"]
    var outputWidth: Int = 512
    var outputHeight: Int = 512
    var canvasMode: String = "uniform_to_largest"
    var bitmapExportMode: String = "transparent_preserve_interior"
    var padding: Int = 12
    var minArea: Int = 200
    var mergeGap: Int = 13
    /// How an SVG sheet is cut into icons: "auto" follows the artwork,
    /// "shape" gives every element its own file, "cluster" groups touching
    /// shapes by pixels. Mirrors SVG_SPLIT_MODES in the engine schema.
    var svgSplit: String = "auto"
    /// What each layer of an exported PSD is made of, and where it sits.
    /// Mirrors PSD_LAYER_MODES and PSD_LAYOUTS in the engine schema.
    var psdLayers: String = "bitmap"
    var psdLayout: String = "sheet"
    var lastInputPath: String = ""
    var lastOutputDir: String = ""
}

extension KeyedDecodingContainer {
    /// Decode a key, falling back to `fallback` when it is absent or unreadable.
    func value<T: Decodable>(_ key: Key, or fallback: T) -> T {
        ((try? decodeIfPresent(T.self, forKey: key)) ?? nil) ?? fallback
    }
}

// Declared in an extension so the memberwise/default initializer survives.
extension ExtractionSettings {
    /// Decode tolerantly: a settings file written by an older build lacks the
    /// keys added since, and Swift's synthesized Decodable would throw on the
    /// first one — discarding everything the user had configured. Each field
    /// falls back to its default individually, mirroring how the engine's
    /// settings_schema degrades a stale config.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let fallback = ExtractionSettings()
        self.init()
        backendRoot = container.value(.backendRoot, or: fallback.backendRoot)
        backendRootChosen = container.value(.backendRootChosen, or: fallback.backendRootChosen)
        pythonPath = container.value(.pythonPath, or: fallback.pythonPath)
        provider = container.value(.provider, or: fallback.provider)
        ollamaURL = container.value(.ollamaURL, or: fallback.ollamaURL)
        ollamaModel = container.value(.ollamaModel, or: fallback.ollamaModel)
        llamacppURL = container.value(.llamacppURL, or: fallback.llamacppURL)
        llamacppModel = container.value(.llamacppModel, or: fallback.llamacppModel)
        modelsRoot = container.value(.modelsRoot, or: fallback.modelsRoot)
        localModelRoot = container.value(.localModelRoot, or: fallback.localModelRoot)
        localModelName = container.value(.localModelName, or: fallback.localModelName)
        semanticNaming = container.value(.semanticNaming, or: fallback.semanticNaming)
        defaultFormats = container.value(.defaultFormats, or: fallback.defaultFormats)
        outputWidth = container.value(.outputWidth, or: fallback.outputWidth)
        outputHeight = container.value(.outputHeight, or: fallback.outputHeight)
        canvasMode = container.value(.canvasMode, or: fallback.canvasMode)
        bitmapExportMode = container.value(.bitmapExportMode, or: fallback.bitmapExportMode)
        padding = container.value(.padding, or: fallback.padding)
        minArea = container.value(.minArea, or: fallback.minArea)
        mergeGap = container.value(.mergeGap, or: fallback.mergeGap)
        svgSplit = container.value(.svgSplit, or: fallback.svgSplit)
        psdLayers = container.value(.psdLayers, or: fallback.psdLayers)
        psdLayout = container.value(.psdLayout, or: fallback.psdLayout)
        lastInputPath = container.value(.lastInputPath, or: fallback.lastInputPath)
        lastOutputDir = container.value(.lastOutputDir, or: fallback.lastOutputDir)
    }
}

// MARK: - Engine-reported model runtime
//
// These mirror services/model_registry.py and services/first_run.py. Discovery
// and readiness are the engine's job -- reimplementing them in Swift is what
// left the Mac app Ollama-only while the engine gained a second backend.

struct ModelDescriptorRecord: Codable, Hashable, Identifiable {
    let name: String
    let source: String
    let location: String
    let priority: Int
    let recommendation: String
    let supportsVision: Bool

    var id: String { "\(source)/\(name)" }
}

struct StartableModelRecord: Codable, Hashable, Identifiable {
    let displayName: String
    let priority: Int
    let source: String

    var id: String { displayName }
}

struct BackendAvailability: Codable, Equatable {
    let ollamaReachable: Bool
    let llamacppBinary: Bool
}

extension BackendAvailability {
    /// The engine probes the backends once per command, so a refresh produces
    /// two reports seconds apart. Trust whichever one got an answer: a probe
    /// can time out and report a running backend as absent, but it cannot
    /// invent one, and a wrong "available" is corrected by preflight at once
    /// while a wrong "not running" hides a working backend behind a dead end.
    static func merged(_ first: BackendAvailability?, _ second: BackendAvailability?) -> BackendAvailability? {
        guard let first else { return second }
        guard let second else { return first }
        return BackendAvailability(
            ollamaReachable: first.ollamaReachable || second.ollamaReachable,
            llamacppBinary: first.llamacppBinary || second.llamacppBinary)
    }
}

struct ModelsRecord: Codable {
    let backends: BackendAvailability
    let ollama: [ModelDescriptorRecord]
    let llamacpp: [ModelDescriptorRecord]
    let llamacppStartable: [StartableModelRecord]
    let directory: [ModelDescriptorRecord]
}

struct SetupCandidateRecord: Codable, Hashable, Identifiable {
    let key: String
    let displayName: String
    let recommendation: String
    let backend: String
    let installed: Bool
    let approxGB: Double
    let defaultSelected: Bool
    let label: String

    var id: String { "\(backend)/\(key)" }
}

struct SetupStatusRecord: Codable {
    let backends: BackendAvailability
    let setupMarked: Bool
    let needsFirstRun: Bool
    let candidates: [SetupCandidateRecord]
}

struct InstallProgressRecord: Codable {
    let backend: String
    let modelKey: String
    let phase: String
    let completed: Int
    let total: Int
    let fraction: Double
    let message: String
}

struct InstalledRecord: Codable {
    let key: String
    let backend: String
    let provider: String
    let ollamaModel: String
    let llamacppModel: String
    let semanticNaming: Bool
}

struct ServerRecord: Codable {
    let running: Bool
    let model: String?
    let message: String
}

struct ExtractedIconRecord: Codable, Identifiable, Hashable {
    let index: Int
    let stem: String
    let outputs: [String: String]
    let previewPath: String?
    let canvasSize: [Int]
    let sourceSize: [Int]
    let sourceBounds: [Int]
    let metadataPath: String?
    /// "named", "failed", or "not_requested" -- see the engine's extraction_types.
    let namingStatus: String?
    let namingError: String?
    let semanticTags: [String]?
    let semanticConfidence: Double?

    /// Unique across a whole run, which `index` is not: a folder run numbers
    /// every sheet's icons from one, so five sheets each hold an `index == 1`.
    /// The results list is a `ForEach` over `Identifiable` and resolves a
    /// click by finding the first record with a matching id, so a repeated id
    /// drops rows and previews the wrong icon.
    var id: String {
        // The exported path is unique by construction; the stem alone is not.
        // A PSD-only icon has no file of its own, but always has metadata.
        ownFile ?? "\(index)-\(stem)"
    }

    /// A file written for this icon alone.
    private var ownFile: String? {
        outputs.sorted { $0.key < $1.key }.first?.value ?? metadataPath
    }

    /// The sheet this icon came from, when the run had more than one.
    ///
    /// A folder run writes `<output>/<sheet>/<format>/icon_001.svg`, so the
    /// grandparent of the file names the sheet. nil when there is no export
    /// to read it from.
    var sheetFolder: String? {
        guard let path = ownFile else { return nil }
        let folder = URL(fileURLWithPath: path).deletingLastPathComponent().deletingLastPathComponent()
        let name = folder.lastPathComponent
        return name.isEmpty || name == "/" ? nil : name
    }

    var wasNamed: Bool { namingStatus == "named" }
    var namingDidFail: Bool { namingStatus == "failed" }
}

/// What semantic naming was asked to do, and what it achieved.
struct NamingSummaryRecord: Codable, Equatable {
    let requested: Bool
    let provider: String?
    let model: String?
    let named: Int
    let failed: Int
    let errors: [String]
    let summary: String
}

/// What the export commit changed in the output folder.
struct CommitReportRecord: Codable, Equatable {
    let written: Int
    let replaced: Int
    let preserved: Int
}

struct ExtractionResultRecord: Codable {
    let inputPath: String
    let outputDir: String
    let providerSummary: String
    let icons: [ExtractedIconRecord]
    let engineVersion: String?
    let naming: NamingSummaryRecord?
    let commit: CommitReportRecord?
    let warnings: [String]?
}

/// Backend readiness, reported before extraction begins.
struct PreflightRecord: Codable {
    let ok: Bool
    let provider: String
    let message: String
    let model: String?
    let visionCapable: Bool?
}

/// A structured failure from the bridge. `recoverable` marks the case the user
/// can answer -- an unreachable model, which they may choose to export past.
struct BridgeErrorRecord: Codable {
    let kind: String
    let message: String
    let provider: String?
    let recoverable: Bool?
}

struct ProgressEvent: Codable {
    let phase: String
    let current: Int
    let total: Int
    let message: String

    var fraction: Double {
        guard total > 0 else { return 0 }
        return min(max(Double(current) / Double(total), 0), 1)
    }
}

enum ExtractionPhaseState: Equatable {
    case idle
    case running
    case success(String)
    case failed(String)
}
