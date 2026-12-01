import AppKit
import Carbon
import ExopenCore

/// Reads what the user is looking at in Finder, for actions that don't come with paths (shortcuts, the
/// menu bar).
@MainActor
public enum FinderSelection {
    public static let finderBundleIdentifier = "com.apple.finder"

    /// The selected items, or else the folder of the front Finder window. Empty when Finder has neither,
    /// or shows something that isn't a folder (Recents, search results).
    public static func current() throws(ScriptFailure) -> [URL] {
        let result = try AppleScriptRunner.shared.run(script, arguments: [])
        guard result.numberOfItems > 0 else { return [] }
        return (1...result.numberOfItems).compactMap { index in
            result.atIndex(index)?.stringValue.map { URL(filePath: $0) }
        }
    }

    /// Fixed source; it takes no parameters at all.
    static let script = ScriptSource(application: "Finder", source: """
        on selected_paths()
            tell application id "com.apple.finder"
                set thePaths to {}
                try
                    repeat with theItem in (selection as alias list)
                        set end of thePaths to POSIX path of theItem
                    end repeat
                end try
                if thePaths is {} then
                    try
                        set end of thePaths to POSIX path of (target of front Finder window as alias)
                    end try
                end if
                return thePaths
            end tell
        end selected_paths
        """, handler: "selected_paths")

    /// The fallback target when Finder has nothing to offer.
    public static var desktop: URL {
        FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first ?? URL.homeDirectory
    }
}

/// Whether Exopen may send Apple events to an app (Privacy & Security › Automation).
public enum AutomationPermission: Sendable, Equatable {
    case granted
    case denied
    /// Not asked yet, or the app isn't running so macOS can't tell.
    case undetermined

    /// The current state. With `ask`, macOS shows its consent prompt when the user hasn't decided yet.
    /// The call can block while the prompt is up, so it runs off the main thread.
    public static func check(bundleIdentifier: String, ask: Bool) async -> AutomationPermission {
        await Task.detached(priority: .userInitiated) {
            let target = NSAppleEventDescriptor(bundleIdentifier: bundleIdentifier)
            guard let descriptor = target.aeDesc else { return .undetermined }
            let status = AEDeterminePermissionToAutomateTarget(descriptor, typeWildCard, typeWildCard, ask)
            switch status {
            case noErr: return .granted
            case OSStatus(errAEEventNotPermitted): return .denied
            default: return .undetermined
            }
        }.value
    }

    /// Privacy & Security › Automation in System Settings.
    public static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!
}

/// Finder's windows, without Apple events: the window list gives position and size without any permission
/// (only window titles would need Screen Recording).
public enum FinderWindows {
    /// The frame of the Finder window at a point, in AppKit screen coordinates: the frontmost normal
    /// window there, if it is Finder's. `nil` over another app's window, or over the Desktop (Finder draws it,
    /// but below the normal window layer).
    @MainActor
    public static func frame(at point: CGPoint) -> CGRect? {
        guard let finder = NSRunningApplication.runningApplications(withBundleIdentifier: FinderSelection.finderBundleIdentifier).first
        else { return nil }
        // Front to back: the first normal window containing the point is the one the user sees there.
        guard let window = normalWindows().first(where: { $0.frame.contains(point) }) else { return nil }
        return window.owner == finder.processIdentifier ? window.frame : nil
    }

    /// The frame of Finder's front window, in AppKit screen coordinates, while Finder is the active app;
    /// otherwise `nil`. For a drag whose starting point isn't known (a finger drag leaves the cursor where it
    /// was): one that begins while Finder is active most likely comes from its front window.
    @MainActor
    public static func frontFrame() -> CGRect? {
        guard let finder = NSWorkspace.shared.frontmostApplication,
              finder.bundleIdentifier == FinderSelection.finderBundleIdentifier
        else { return nil }
        return normalWindows().first { $0.owner == finder.processIdentifier }?.frame
    }

    /// The on-screen windows of the normal layer, front to back, in AppKit screen coordinates.
    @MainActor
    private static func normalWindows() -> [(owner: pid_t, frame: CGRect)] {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.compactMap { info in
            guard info[kCGWindowLayer as String] as? Int == 0,
                  let owner = info[kCGWindowOwnerPID as String] as? pid_t,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let windowListRect = CGRect(dictionaryRepresentation: bounds)
            else { return nil }
            return (owner, appKitRect(fromWindowList: windowListRect))
        }
    }

    /// Whether a drag is on screen: while one lasts, the window server shows a window at the dragging level
    /// (a finger drag on a touch screen draws it across the whole screen). Needs no permission.
    public static var isDragShowing: Bool {
        let level = Int(CGWindowLevelForKey(.draggingWindow))
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.contains { $0[kCGWindowLayer as String] as? Int == level }
    }

    /// The window list measures from the top left of the main display, AppKit from its bottom left.
    @MainActor
    static func appKitRect(fromWindowList rect: CGRect) -> CGRect {
        let mainHeight = NSScreen.screens.first?.frame.height ?? 0
        return CGRect(x: rect.minX, y: mainHeight - rect.maxY, width: rect.width, height: rect.height)
    }
}
