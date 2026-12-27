import Foundation

/// The ranges the number fields accept.
///
/// The minimums mirror the engine's settings schema, which replaces anything
/// lower with its default rather than refusing it.
enum SettingLimits {
    /// The engine re-reads its own exports with Pillow, which refuses an image
    /// above about 179 million pixels. A square canvas this size stays below.
    static let canvasSide = 1...12_000
    static let padding = 0...Int.max
    static let minArea = 1...Int.max
    static let mergeGap = 1...Int.max
}

extension Int {
    func clamped(to range: ClosedRange<Int>) -> Int {
        Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}
