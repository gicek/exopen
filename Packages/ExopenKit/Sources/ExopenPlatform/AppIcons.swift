import AppKit
import ExopenCore

/// App icons at menu size, cached by app path.
@MainActor
public final class AppIcons {
    public static let shared = AppIcons()
    private var cache: [String: NSImage] = [:]

    public func icon(forApplicationAt url: URL, size: CGFloat = 16) -> NSImage {
        let key = "\(url.path)#\(size)"
        if let cached = cache[key] { return cached }
        // A copy, so resizing doesn't change the image NSWorkspace shares with others.
        let icon = NSWorkspace.shared.icon(forFile: url.path).copy() as! NSImage
        icon.size = NSSize(width: size, height: size)
        cache[key] = icon
        return icon
    }

    public func removeAll() {
        cache.removeAll()
    }

    /// The symbol for Copy Path, a template image so it follows the menu's appearance.
    public static func copyPathSymbol() -> NSImage? {
        let image = NSImage(systemSymbolName: "doc.on.doc", accessibilityDescription: nil)
        image?.isTemplate = true
        return image
    }
}
