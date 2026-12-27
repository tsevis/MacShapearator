import AppKit
import Foundation

/// Backend readiness, model discovery, and model installation — all delegated
/// to the engine.
///
/// This replaces a Swift reimplementation of those checks that only understood
/// Ollama. Asking the engine means both backends work, and future engine
/// improvements arrive without a corresponding Swift change.
@MainActor
final class ModelRuntimeViewModel: ObservableObject {
    @Published private(set) var preflight: PreflightRecord?
    @Published private(set) var models: ModelsRecord?
    @Published private(set) var setup: SetupStatusRecord?

    @Published private(set) var isRefreshing = false
    @Published private(set) var installingKey: String?
    @Published private(set) var installProgress: Double = 0
    @Published var statusMessage = "Checking local model runtimes..."
    @Published var lastError: String?

    private let launch: BridgeRunner.Launcher
    private var installSession: BridgeSession?
    private var installCancelled = false

    init(launch: @escaping BridgeRunner.Launcher = BridgeRunner.launch) {
        self.launch = launch
    }

    var backends: BackendAvailability? { .merged(models?.backends, setup?.backends) }
    var isInstalling: Bool { installingKey != nil }

    /// Vision models the engine can actually use for the active provider.
    func availableModels(for provider: String) -> [ModelDescriptorRecord] {
        switch provider {
        case "ollama": return models?.ollama.filter(\.supportsVision) ?? []
        case "llamacpp": return models?.llamacpp ?? []
        case "directory": return models?.directory ?? []
        default: return []
        }
    }

    var startableLlamaModels: [StartableModelRecord] { models?.llamacppStartable ?? [] }

    // MARK: - Queries

    func refresh(using settings: ExtractionSettings) {
        guard !isRefreshing, !isInstalling else { return }
        isRefreshing = true
        statusMessage = "Checking local model runtimes..."
        Task {
            // Sequentially, not concurrently: both commands start a Python
            // interpreter that imports the engine, and two cold starts racing
            // each other have been seen to time out one backend probe and
            // report a running Ollama as absent.
            models = await query(ModelsRecord.self, tag: "MODELS", command: "models", settings: settings)
            setup = await query(SetupStatusRecord.self, tag: "SETUP", command: "setup-status", settings: settings)
            await refreshPreflight(using: settings)
            isRefreshing = false
        }
    }

    /// Ask the engine whether the configured backend is ready to name icons.
    func refreshPreflight(using settings: ExtractionSettings) async {
        guard settings.provider == "ollama" || settings.provider == "llamacpp" else {
            preflight = nil
            statusMessage = "Geometry only — no model needed."
            return
        }
        preflight = await query(PreflightRecord.self, tag: "PREFLIGHT", command: "preflight", settings: settings)
        statusMessage = preflight?.message ?? statusMessage
    }

    // MARK: - Actions

    func install(candidate: SetupCandidateRecord, settings: ExtractionSettings, onComplete: @escaping (InstalledRecord) -> Void) {
        guard !isInstalling else { return }
        installingKey = candidate.id
        installProgress = 0
        installCancelled = false
        lastError = nil
        statusMessage = "Downloading \(candidate.displayName)…"

        Task {
            var installed: InstalledRecord?
            var failure: String?
            do {
                let session = try launch(
                    settings, AppRuntime.engineBridgeScriptName,
                    ["install", "--key", candidate.key, "--backend", candidate.backend])
                installSession = session
                // Drained here on the main actor, so progress cannot arrive
                // out of order and these locals need no synchronisation.
                for await event in session.events {
                    switch event.tag {
                    case "PROGRESS":
                        if let progress = event.decode(InstallProgressRecord.self) {
                            installProgress = progress.fraction
                            statusMessage = progress.message
                        }
                    case "INSTALLED":
                        installed = event.decode(InstalledRecord.self)
                    case "ERROR":
                        failure = event.decode(BridgeErrorRecord.self)?.message
                    default:
                        break
                    }
                }
                let outcome = await session.waitForExit()
                if installed == nil, failure == nil, !outcome.succeeded {
                    failure = outcome.standardError.isEmpty
                        ? "The download exited with status \(outcome.terminationStatus)."
                        : String(outcome.standardError.suffix(2000))
                }
            } catch {
                failure = error.localizedDescription
            }

            installSession = nil
            installingKey = nil
            installProgress = 0
            if let installed {
                statusMessage = "\(candidate.displayName) is ready."
                onComplete(installed)
                refresh(using: settings)
            } else if installCancelled {
                statusMessage = "Download cancelled."
            } else {
                lastError = failure ?? "The download did not complete."
                statusMessage = "Download failed."
            }
        }
    }

    /// Stop the download. What has arrived stays on disk, and downloading the
    /// same model again continues from there.
    func cancelInstall() {
        guard let installSession else { return }
        installCancelled = true
        statusMessage = "Stopping…"
        installSession.cancel()
    }

    /// Start llama-server for a downloaded model, so the user does not have to
    /// run it from a terminal.
    func startLlamaServer(model: String, settings: ExtractionSettings) {
        guard !isInstalling else { return }
        statusMessage = "Starting llama.cpp server…"
        Task {
            do {
                let record = try await BridgeRunner.first(
                    ServerRecord.self, tag: "SERVER",
                    settings: settings,
                    scriptName: AppRuntime.engineBridgeScriptName,
                    arguments: ["start-server", "--key", model]
                )
                statusMessage = record.message
                refresh(using: settings)
            } catch {
                lastError = error.localizedDescription
                statusMessage = "Could not start llama.cpp."
            }
        }
    }

    func openInstallPage() {
        guard let url = URL(string: "https://ollama.com/download") else { return }
        NSWorkspace.shared.open(url)
    }

    func openModelLibrary() {
        guard let url = URL(string: "https://ollama.com/library") else { return }
        NSWorkspace.shared.open(url)
    }

    // MARK: - Internals

    private func query<T: Decodable & Sendable>(
        _ type: T.Type, tag: String, command: String, settings: ExtractionSettings
    ) async -> T? {
        do {
            return try await BridgeRunner.first(
                type, tag: tag,
                settings: settings,
                scriptName: AppRuntime.engineBridgeScriptName,
                arguments: [command]
            )
        } catch {
            lastError = error.localizedDescription
            return nil
        }
    }
}
