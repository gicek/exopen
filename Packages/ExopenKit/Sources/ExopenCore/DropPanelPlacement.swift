import CoreGraphics

/// Where the drop panel goes while files are dragged. All rectangles are in screen coordinates with the
/// origin at the bottom left, as AppKit uses them.
public enum DropPanelPlacement {
    /// Space between the Finder window and the panel beside it, or the window's edge and the panel inside.
    public static let gap: CGFloat = 10
    /// The panel stays this far inside the screen's visible area.
    public static let margin: CGFloat = 8

    /// Beside the right edge of the Finder window the drag came from, centered on it vertically. Where the
    /// screen ends before the panel fits there, inside the window along its right edge. For any other drag
    /// (no window), in the bottom-right corner of the screen.
    public static func frame(size: CGSize, finderWindow window: CGRect?, screen: CGRect) -> CGRect {
        guard let window else {
            return CGRect(x: screen.maxX - size.width - 2 * margin, y: screen.minY + 2 * margin, width: size.width, height: size.height)
        }
        var x = window.maxX + gap
        if x + size.width > screen.maxX - margin {
            // Inside, against the right edge of the window, or of the screen if the window runs past it.
            x = min(window.maxX, screen.maxX) - size.width - gap
        }
        x = max(x, screen.minX + margin)
        let centered = window.midY - size.height / 2
        let y = min(max(centered, screen.minY + margin), screen.maxY - size.height - margin)
        return CGRect(x: x, y: y, width: size.width, height: size.height)
    }
}
