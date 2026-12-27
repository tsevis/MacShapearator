import Foundation

/// The ranges the number fields accept.
///
/// The minimums mirror the engine's settings schema, which replaces anything
/// lower with its default rather than refusing it.
enum SettingLimits {
    /// The engine re-reads its own exports with Pillow, which refuses an image
    /// above about 179 million pixels. A square canvas this size stays below.
    /// Below 16 pixels an icon is no longer recognisable, only a typing slip.
    static let canvasSide = 16...12_000
    static let padding = 0...Int.max
    static let minArea = 1...Int.max
    static let mergeGap = 1...Int.max

    /// A stored value too small to mean anything becomes the default, which is
    /// what the engine made of it; one too large becomes the largest allowed.
    static func repaired(_ value: Int, in range: ClosedRange<Int>, fallback: Int) -> Int {
        value < range.lowerBound ? fallback : value.clamped(to: range)
    }
}

extension Int {
    func clamped(to range: ClosedRange<Int>) -> Int {
        Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}
