import Foundation

/// One tagged line from a bridge script: `TAG\t{json}`.
struct BridgeEvent: Sendable {
    let tag: String
    let data: Data

    func decode<T: Decodable>(_ type: T.Type) -> T? {
        try? JSONDecoder().decode(type, from: data)
    }
}

enum BridgeFailure: Error, LocalizedError {
    case engineUnavailable(String)
    case launchFailed(String)
    case reported(BridgeErrorRecord)

    var errorDescription: String? {
        switch self {
        case .engineUnavailable(let message), .launchFailed(let message):
            return message
        case .reported(let record):
            return record.message
        }
    }
}

/// Runs a Python bridge script and streams its tagged output.
///
/// Both bridges — extraction and engine services — speak the same protocol, so
/// process setup, environment, and line framing live here once.
enum BridgeRunner {
    /// Everything a bridge process needs to start.
    struct Context {
        let script: URL
        let python: URL
        let backend: URL
        /// Temporary; the caller deletes it when the process has finished.
        let settingsFile: URL
        let environment: [String: String]
    }

    /// Resolve the engine and interpreter, and write the settings payload the
    /// scripts read. Throws with a user-facing message when anything is missing.
    static func prepare(settings: ExtractionSettings, scriptName: String) throws -> Context {
        guard let backend = AppRuntime.resolveBackendRoot(from: settings.backendRoot) else {
            throw BridgeFailure.engineUnavailable(
                "The bundled or configured extractor backend could not be found.")
        }
        if let problem = AppRuntime.engineCompatibilityProblem(at: backend) {
            throw BridgeFailure.engineUnavailable(problem)
        }
        guard let script = AppRuntime.resolveBridgeScript(named: scriptName) else {
            throw BridgeFailure.engineUnavailable("The bundled bridge script \(scriptName) could not be found.")
        }
        guard let python = AppRuntime.resolvePythonExecutable(from: settings.pythonPath) else {
            throw BridgeFailure.engineUnavailable(
                "No usable Python runtime was found. Rebuild the app bundle or choose a valid Python path.")
        }

        var payload = settings
        payload.backendRoot = backend.path
        payload.pythonPath = python.path

        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("MacShapearator", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let settingsFile = directory.appendingPathComponent("settings-\(UUID().uuidString).json")
        do {
            try JSONEncoder().encode(payload).write(to: settingsFile, options: .atomic)
        } catch {
            throw BridgeFailure.launchFailed("Could not write temporary settings: \(error.localizedDescription)")
        }

        return Context(
            script: script, python: python, backend: backend, settingsFile: settingsFile,
            environment: environment(backend: backend, python: python))
    }

    /// Starts a bridge process: settings, script name, arguments. A seam, so
    /// the view models can be tested against a scripted child process.
    typealias Launcher = @MainActor @Sendable (ExtractionSettings, String, [String]) throws -> BridgeSession

    static let launch: Launcher = { settings, scriptName, arguments in
        try start(settings: settings, scriptName: scriptName, arguments: arguments)
    }

    /// Start a bridge process, already wired to the engine and interpreter.
    ///
    /// The caller drains `events` on its own actor. The temporary settings
    /// file goes away with the process, so nobody has to outlive the run.
    static func start(
        settings: ExtractionSettings,
        scriptName: String,
        arguments: [String]
    ) throws -> BridgeSession {
        let context = try prepare(settings: settings, scriptName: scriptName)
        return try BridgeSession(
            executable: context.python,
            arguments: [context.script.path, "--settings", context.settingsFile.path] + arguments,
            currentDirectory: context.backend,
            environment: context.environment,
            removingOnExit: context.settingsFile)
    }

    /// Run a script and return the first event carrying `tag`.
    static func first<T: Decodable & Sendable>(
        _ type: T.Type,
        tag: String,
        settings: ExtractionSettings,
        scriptName: String,
        arguments: [String]
    ) async throws -> T {
        let session = try start(settings: settings, scriptName: scriptName, arguments: arguments)
        var collected: [BridgeEvent] = []
        for await event in session.events {
            collected.append(event)
        }
        return try firstEvent(type, tag: tag, in: collected, outcome: await session.waitForExit())
    }

    /// Pick the answer out of a finished run, or explain why there is none.
    static func firstEvent<T: Decodable & Sendable>(
        _ type: T.Type,
        tag: String,
        in events: [BridgeEvent],
        outcome: BridgeOutcome
    ) throws -> T {
        if let decoded = events.first(where: { $0.tag == tag })?.decode(type) {
            return decoded
        }
        // The engine's own words outrank the exit code: an ERROR line is
        // written for the user, stderr is written for whoever built the app.
        if let reported = events.first(where: { $0.tag == "ERROR" })?.decode(BridgeErrorRecord.self) {
            throw BridgeFailure.reported(reported)
        }
        var message = "The engine returned no \(tag) response."
        if !outcome.succeeded {
            message += " It exited with status \(outcome.terminationStatus)."
        }
        if !outcome.standardError.isEmpty {
            message += "\n\n\(outcome.standardError.suffix(2000))"
        }
        throw BridgeFailure.launchFailed(message)
    }

    static func environment(backend: URL, python: URL) -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        let currentPath = env["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
        var entries = [python.deletingLastPathComponent().path]
        if let bundledBin = AppRuntime.bundledBinDirectory()?.path {
            entries.append(bundledBin)
        }
        if let inkscape = AppRuntime.bundledInkscapeExecutable()?.deletingLastPathComponent().path {
            entries.append(inkscape)
        }
        entries.append(currentPath)
        env["PATH"] = entries.joined(separator: ":")
        if let pythonRoot = AppRuntime.bundledPythonRoot()?.appendingPathComponent("python").path {
            env["PYTHONHOME"] = pythonRoot
        }
        env["PYTHONNOUSERSITE"] = "1"
        // The engine is imported from inside the app bundle, and Python caches
        // bytecode next to the source. Writing __pycache__ there adds files to
        // a sealed bundle, and codesign then reports the app as invalid -- a
        // notarized build breaking its own signature on first use.
        env["PYTHONDONTWRITEBYTECODE"] = "1"
        env["SHAPEARATOR_BUNDLED_BACKEND"] = backend.path
        return env
    }
}
