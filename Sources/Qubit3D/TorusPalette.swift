import AppKit

/// Colors shared between the torus SceneKit view and the SwiftUI legend.
///
/// Computed properties keep this free of global mutable state under Swift 6
/// concurrency checking.
enum TorusPalette {
    static var qubit: NSColor { NSColor(white: 0.55, alpha: 1) }
    static var xError: NSColor { NSColor(red: 0.25, green: 0.8, blue: 1.0, alpha: 1) }
    static var zError: NSColor { NSColor(red: 1.0, green: 0.55, blue: 0.15, alpha: 1) }
    static var both: NSColor { NSColor(red: 0.75, green: 0.45, blue: 1.0, alpha: 1) }
    static var correction: NSColor { NSColor(red: 0.35, green: 0.95, blue: 0.5, alpha: 1) }
    static var residual: NSColor { NSColor(red: 1.0, green: 0.2, blue: 0.65, alpha: 1) }

    static var eAnyon: NSColor { zError }
    static var mAnyon: NSColor { xError }

    static var logicalX: NSColor { NSColor(red: 0.3, green: 0.7, blue: 1.0, alpha: 1) }
    static var logicalZ: NSColor { NSColor(red: 1.0, green: 0.35, blue: 0.25, alpha: 1) }
}
