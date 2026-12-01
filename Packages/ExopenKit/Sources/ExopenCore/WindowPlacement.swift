import CoreGraphics

/// Where Exopen's own windows (the setup guide, Settings) open. `NSWindow.center()` puts a window
/// "somewhat above center": on a laptop screen, a third of the free space above it and two thirds below,
/// close under the menu bar. Exopen's windows open in the middle of the visible area instead. Rectangles
/// are in screen coordinates with the origin at the bottom left, as AppKit uses them.
public enum WindowPlacement {
    /// The origin of a window of `size` centered in `visible` (the screen without the menu bar and the
    /// Dock), on whole points. A window larger than the area keeps its top left corner inside it, where
    /// the title bar and the close button are.
    public static func centeredOrigin(size: CGSize, in visible: CGRect) -> CGPoint {
        let x = max(visible.minX, visible.minX + (visible.width - size.width) / 2)
        let y = min(visible.maxY - size.height, visible.minY + (visible.height - size.height) / 2)
        return CGPoint(x: x.rounded(), y: y.rounded())
    }
}
