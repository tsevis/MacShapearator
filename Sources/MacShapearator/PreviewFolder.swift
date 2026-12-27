import Foundation

/// A run's thumbnails: scratch files that go away with whoever holds this.
///
/// Letting go covers a new run and a closed window. Quitting runs no
/// `deinit`, so the holder has to call `remove()` for that.
final class PreviewFolder: Sendable {
    let url: URL

    init() {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacShapearator", isDirectory: true)
            .appendingPathComponent("previews-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit {
        remove()
    }

    func remove() {
        try? FileManager.default.removeItem(at: url)
    }
}
