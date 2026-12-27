import Foundation

/// Holds the line under the input box, so that drawing the window does not
/// count the folder again each time.
@MainActor
final class InputSummaryModel: ObservableObject {
    @Published private(set) var text: String?

    private var latestPath: String?
    private let describe: @Sendable (String) -> String?

    init(describe: @escaping @Sendable (String) -> String? = { InputSummary.describe(path: $0) }) {
        self.describe = describe
    }

    /// Look at the disk again, away from the main thread.
    func refresh(path: String) async {
        latestPath = path
        let answer = await Task.detached { [describe] in describe(path) }.value
        guard path == latestPath else { return }  // another was chosen meanwhile
        text = answer
    }
}
