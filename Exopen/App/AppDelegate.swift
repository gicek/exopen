import AppKit
import ExopenCore
import ExopenPlatform

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    // Created before launch finishes: a launch caused by an exopen:// URL can deliver it early.
    let model = AppModel()
    private let updates = UpdateController()
    private lazy var performer = ActionPerformer(model: model)
    private lazy var statusItem = StatusItemController(model: model, performer: performer, updates: updates)
    private lazy var hotkeys = HotkeyController(model: model, performer: performer)
    private lazy var dropPanel = DropPanelController(model: model, performer: performer)
    // Created when first shown, so their windows only exist when the user asked for them.
    private var settingsWindow: SettingsWindowController?
    private var onboardingWindow: OnboardingWindowController?

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.make(updates: updates)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if DebugRendering.renderIfRequested(model: model) {
            NSApp.terminate(nil)
            return
        }
        #endif
        model.settingsDidChange = { [weak self] old in self?.settingsDidChange(from: old) }
        updates.windowWillShow = { [weak self] in
            self?.becomeRegularApp()
            NSApp.activate()
        }
        updates.start()
        statusItem.isVisible = model.settings.showsMenuBarIcon
        hotkeys.start()
        dropPanel.update()

        // Pick up apps installed or removed while Exopen was running.
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.model.refreshInstalledApps() }
        }

        // System Settings is where both setup steps are changed, so recheck whenever Exopen comes back.
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                Task { await self.model.setup.refresh() }
            }
        }
        Task {
            await model.setup.refresh()
            // After Exopen's processes were force quit, Finder has dropped the extension; repair it.
            try? await Task.sleep(for: .seconds(3))
            await model.setup.repairIfNeeded()
        }

        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { [weak self] _ in
            // The closing window is still visible during the notification; check once it is gone.
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.returnToMenuBarIfNoWindows() }
            }
        }

        if !model.settings.completedOnboarding {
            showOnboarding()
            // Turning the extension on is no permission, just a switch, so the first launch flips it: the
            // context menu and toolbar button are what Exopen is for. The guide shows the switch, already on.
            Task { await model.setup.enableExtension(showsSystemSettingsOnFailure: false) }
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls { performer.handle(url) }
    }

    /// Opening Exopen while it runs shows the settings: the only way back when the menu bar icon is hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return false
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    func showOnboarding() {
        model.refreshInstalledApps()
        if onboardingWindow == nil {
            let controller = OnboardingWindowController(model: model)
            controller.openSettings = { [weak self] in self?.showSettings() }
            onboardingWindow = controller
        }
        becomeRegularApp()
        onboardingWindow?.show()
    }

    func showSettings() {
        model.refreshInstalledApps()
        if settingsWindow == nil { settingsWindow = SettingsWindowController(model: model, updates: updates) }
        becomeRegularApp()
        settingsWindow?.show()
    }

    // MARK: Activation policy

    // Exopen is a menu bar agent (LSUIElement). macOS doesn't give activation back to agent apps, so a
    // window of one stays inactive and drops behind after another app took focus (a screenshot tool, a
    // permission prompt). While one of its windows is open (Settings, the setup guide, an update), Exopen
    // is a regular app instead: in the Dock and ⌘Tab, with its own menu bar, its windows behaving like any
    // other app's.

    private func becomeRegularApp() {
        if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
    }

    private func returnToMenuBarIfNoWindows() {
        // Titled windows only: the menu bar item and the drop panel are windows too.
        let hasOpenWindow = NSApp.windows.contains { $0.isVisible && $0.styleMask.contains(.titled) }
        if !hasOpenWindow, NSApp.activationPolicy() != .accessory { NSApp.setActivationPolicy(.accessory) }
    }

    private func settingsDidChange(from old: ExopenSettings) {
        let settings = model.settings
        if settings.showsMenuBarIcon != old.showsMenuBarIcon { statusItem.isVisible = settings.showsMenuBarIcon }
        if settings.shortcutsOnlyInFinder != old.shortcutsOnlyInFinder { hotkeys.updateAvailability() }
        if settings.showsDropPanel != old.showsDropPanel { dropPanel.update() }
    }
}

/// The main menu. Nobody sees it (Exopen is an agent app), but it carries the key equivalents: without an
/// Edit menu, ⌘C and ⌘V don't work in the settings text fields.
@MainActor
enum MainMenu {
    static func make(updates: UpdateController) -> NSMenu {
        let main = NSMenu()

        let app = NSMenu()
        app.addItem(withTitle: String(localized: "Check for Updates"), action: #selector(UpdateController.checkForUpdates(_:)), keyEquivalent: "").target = updates
        app.addItem(.separator())
        app.addItem(withTitle: String(localized: "Settings"), action: #selector(AppDelegate.openSettings(_:)), keyEquivalent: ",")
        app.addItem(.separator())
        app.addItem(withTitle: String(localized: "Quit Exopen"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        main.addItem(submenu: app, title: "Exopen")

        let edit = NSMenu(title: String(localized: "Edit"))
        edit.addItem(withTitle: String(localized: "Undo"), action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: String(localized: "Redo"), action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: String(localized: "Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: String(localized: "Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: String(localized: "Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: String(localized: "Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        main.addItem(submenu: edit, title: edit.title)

        let window = NSMenu(title: String(localized: "Window"))
        window.addItem(withTitle: String(localized: "Close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        window.addItem(withTitle: String(localized: "Minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        main.addItem(submenu: window, title: window.title)
        return main
    }
}

extension AppDelegate {
    @objc func openSettings(_ sender: Any?) {
        showSettings()
    }

    @objc func openOnboarding(_ sender: Any?) {
        showOnboarding()
    }
}

extension NSMenu {
    func addItem(submenu: NSMenu, title: String) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = submenu
        addItem(item)
    }
}
