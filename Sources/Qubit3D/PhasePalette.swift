import AppKit

/// Maps a quantum phase in radians to a color.
///
/// Phase 0 is cyan, +-pi is red, and the wheel runs continuously in between.
enum PhasePalette {
    static func hue(for phase: Double) -> Double {
        let normalized = phase / (2 * .pi) + 0.5
        return normalized - floor(normalized)
    }

    static func nsColor(for phase: Double) -> NSColor {
        NSColor(hue: CGFloat(hue(for: phase)), saturation: 0.85, brightness: 0.95, alpha: 1)
    }
}
