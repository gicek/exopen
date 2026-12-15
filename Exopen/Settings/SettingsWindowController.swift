import AppKit
import ExopenCore
import SwiftUI

/// The settings window: ``SettingsView`` under a transparent title bar, so the sidebar runs from the top
/// edge of the window to the bottom. Its size is fixed; a pane longer than the window scrolls.
@MainActor
final class SettingsWindowController: NSWindowController {
    init(model: AppModel, updates: UpdateController) {
        let content = NSHostingController(rootView: SettingsView().environment(model).environment(updates))
        // The window has the size (see center(contentSize:)); the view fills it.
        content.sizingOptions = []

        let window = NSWindow(contentViewController: content)
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        // Not shown, but the window's name for accessibility and Mission Control.
        window.title = String(localized: "Settings")
        window.setFrameAutosaveName("Settings")
        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func show() {
        if window?.isVisible != true { window?.center(contentSize: SettingsView.size) }
        NSApp.activate()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }
}

extension NSWindow {
    /// Sizes the window for `contentSize` and centers it in the visible area of the screen the pointer is
    /// on (WindowPlacement), rather than above the middle as center() does.
    ///
    /// The size is set here because the window can't be trusted to know it: once its content is a view
    /// controller, a SwiftUI window is 0 × 0 until a layout pass after it is shown, and would then grow up
    /// and to the right from the centered origin.
    func center(contentSize: CGSize) {
        let pointer = NSEvent.mouseLocation
        let target = NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) } ?? screen ?? NSScreen.main
        guard let target else { return }
        let size = frameRect(forContentRect: NSRect(origin: .zero, size: contentSize)).size
        setFrame(NSRect(origin: WindowPlacement.centeredOrigin(size: size, in: target.visibleFrame), size: size), display: false)
    }
}
