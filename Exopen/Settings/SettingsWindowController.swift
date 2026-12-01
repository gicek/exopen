import AppKit
import SwiftUI

/// The settings window: a toolbar-style tab view whose panes are SwiftUI forms. The window resizes to
/// each pane, keeping its top edge in place, like the system's own settings windows.
@MainActor
final class SettingsWindowController: NSWindowController {
    private let model: AppModel

    init(model: AppModel, updates: UpdateController) {
        self.model = model
        let tabs = SettingsTabViewController()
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
        if window?.isVisible != true { window?.center() }
        NSApp.activate()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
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
