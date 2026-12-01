import AppKit
import ExopenCore
import SwiftUI

/// The settings window: a toolbar-style tab view whose panes are SwiftUI forms. The window resizes to
/// each pane, keeping its top edge in place, like the system's own settings windows.
@MainActor
final class SettingsWindowController: NSWindowController {
    private let model: AppModel
    private let tabs = SettingsTabViewController()

    init(model: AppModel, updates: UpdateController) {
        self.model = model
        tabs.tabStyle = .toolbar
        tabs.addPane(String(localized: "General"), symbol: "gearshape", height: 480, GeneralPane().environment(model).environment(updates))
        tabs.addPane(String(localized: "Finder"), symbol: "folder", height: 620, FinderPane().environment(model))
        tabs.addPane(String(localized: "Shortcuts"), symbol: "keyboard", height: 300, ShortcutsPane().environment(model))
        tabs.addPane(String(localized: "Apps"), symbol: "square.grid.2x2", height: 620, AppsPane().environment(model))

        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable]
        window.toolbarStyle = .preference
        window.setFrameAutosaveName("Settings")
        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func show() {
        if window?.isVisible != true, let pane = tabs.tabViewItems[tabs.selectedTabViewItemIndex].viewController {
            window?.center(contentSize: pane.preferredContentSize)
        }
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

@MainActor
private final class SettingsTabViewController: NSTabViewController {
    static let width: CGFloat = 640

    func addPane(_ title: String, symbol: String, height: CGFloat, _ view: some View) {
        let controller = NSHostingController(rootView: view.frame(width: Self.width, height: height))
        controller.title = title
        controller.preferredContentSize = NSSize(width: Self.width, height: height)
        let item = NSTabViewItem(viewController: controller)
        item.label = title
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        addTabViewItem(item)
    }

    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        guard let window = view.window, let size = tabViewItem?.viewController?.preferredContentSize else { return }
        var frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: size))
        frame.origin.x = window.frame.minX
        frame.origin.y = window.frame.maxY - frame.height
        window.setFrame(frame, display: true, animate: window.isVisible)
    }
}
