import XCTest
@testable import MacShapearator

/// Stands in for the Python bridge: each launch runs the next shell script,
/// and what the app asked for is kept.
@MainActor
final class ScriptedBridge {
    private var scripts: [String]
    private(set) var launches: [[String]] = []
    private(set) var sessions: [BridgeSession] = []

    init(_ scripts: String...) {
        self.scripts = scripts
    }

    var launcher: BridgeRunner.Launcher {
        { [self] _, _, arguments in try launch(arguments) }
    }

    private func launch(_ arguments: [String]) throws -> BridgeSession {
        launches.append(arguments)
        let session = try BridgeSession(
            executable: URL(fileURLWithPath: "/bin/sh"), arguments: ["-c", scripts.removeFirst()])
        sessions.append(session)
        return session
    }
}

extension XCTestCase {
    /// Let the main actor run until `condition` holds, or fail.
    @MainActor
    func waitUntil(
        _ what: String, file: StaticString = #filePath, line: UInt = #line,
        _ condition: () -> Bool
    ) async throws {
        let deadline = Date().addingTimeInterval(3)
        while !condition() {
            guard Date() < deadline else {
                XCTFail("never happened: \(what)", file: file, line: line)
                throw CancellationError()
            }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    func temporaryFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacShapearatorTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        return folder
    }
}
