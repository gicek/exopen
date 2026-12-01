import AppKit
import ExopenCore
import ExopenPlatform

/// The menu bar icon and its menu. The menu is rebuilt each time it opens, so it always reflects the
/// settings and the installed apps.
@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    private let model: AppModel
    private let performer: ActionPerformer
    private let updates: UpdateController
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    /// The actions behind the current menu's items, by tag.
    private var actions: [ActionID] = []

    init(model: AppModel, performer: ActionPerformer, updates: UpdateController) {
        self.model = model
        self.performer = performer
        self.updates = updates
        super.init()
        statusItem.autosaveName = "Exopen"
        if let button = statusItem.button {
            // A vector template image drawn for the menu bar (Scripts/make_marks.py), 18 pt like system icons.
            let image = NSImage(resource: .menuBarIcon)
            image.size = NSSize(width: 18, height: 18)
            image.isTemplate = true
            image.accessibilityDescription = "Exopen"
            button.image = image
        }
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    var isVisible: Bool {
        get { statusItem.isVisible }
        set { statusItem.isVisible = newValue }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        model.refreshInstalledApps()
        menu.removeAllItems()
        actions = []
        let settings = model.settings
        let catalog = model.catalog

        if let version = updates.pendingVersion {
            let update = NSMenuItem(title: String(localized: "Update to Exopen \(version)"), action: #selector(UpdateController.checkForUpdates(_:)), keyEquivalent: "")
            update.target = updates
            update.image = NSImage(systemSymbolName: "arrow.down.circle", accessibilityDescription: nil)
            menu.addItem(update)
            menu.addItem(.separator())
        }

        if model.setup.extensionNeedsRepair {
            let repair = NSMenuItem(title: String(localized: "Repair Finder Extension"), action: #selector(repairExtension(_:)), keyEquivalent: "")
            repair.target = self
            repair.image = NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: nil)
            menu.addItem(repair)
            menu.addItem(.separator())
        } else if !model.setup.isComplete {
            let finish = NSMenuItem(title: String(localized: "Finish Setup"), action: #selector(AppDelegate.openOnboarding(_:)), keyEquivalent: "")
            finish.image = NSImage(systemSymbolName: "exclamationmark.circle", accessibilityDescription: nil)
            menu.addItem(finish)
            menu.addItem(.separator())
        }

        // Every action here reads the Finder selection; without access to Finder there is nothing to
        // offer but the way to allow it.
        guard model.setup.hasFinderAccess else {
            let allow = NSMenuItem(title: String(localized: "Allow Access to Finder"), action: #selector(allowFinderAccess(_:)), keyEquivalent: "")
            allow.target = self
            allow.image = NSImage(systemSymbolName: "folder.badge.questionmark", accessibilityDescription: nil)
            allow.toolTip = String(localized: "The menu bar opens what is selected in Finder, so Exopen needs to ask Finder.")
            menu.addItem(allow)
            addFooter(to: menu)
            return
        }

        // The defaults first, then everything else in the "Open With" submenu.
        for action in [ActionID.defaultTerminal, .defaultEditor] {
            if case .open(let app)? = try? catalog.resolve(action, settings: settings), model.isInstalled(app) {
                menu.addItem(item(MenuEntry.Title.openIn(app.name).localized, action: action, icon: model.icon(for: app)))
            }
        }
        menu.addItem(item(MenuEntry.Title.copyPath.localized, action: .copyPath, icon: AppIcons.copyPathSymbol()))

        let openWith = NSMenu()
        addSection(String(localized: "Terminals"), apps: catalog.apps(of: .terminal), to: openWith)
        addSection(String(localized: "Editors"), apps: catalog.apps(of: .editor), to: openWith)
        let commands = catalog.commands.compactMap { command -> (CommandAction, AppDescriptor)? in
            guard let terminal = catalog.app(id: command.terminalID), model.isInstalled(terminal) else { return nil }
            return (command, terminal)
        }
        if !commands.isEmpty {
            openWith.addItem(.sectionHeader(title: String(localized: "Commands")))
            for (command, terminal) in commands {
                openWith.addItem(item(command.name, action: .command(command.id), icon: model.icon(for: terminal)))
            }
        }
        menu.addItem(.separator())
        menu.addItem(submenu: openWith, title: String(localized: "Open With"))

        addFooter(to: menu)
    }

    private func addFooter(to menu: NSMenu) {
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Check for Updates"), action: #selector(UpdateController.checkForUpdates(_:)), keyEquivalent: "").target = updates
        menu.addItem(withTitle: String(localized: "Settings"), action: #selector(AppDelegate.openSettings(_:)), keyEquivalent: ",")
        menu.addItem(withTitle: String(localized: "Quit Exopen"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    /// Shows macOS's consent prompt; once it has been answered "Don't Allow", only System Settings can
    /// change it.
    @objc private func allowFinderAccess(_ sender: NSMenuItem) {
        Task {
            if model.setup.finderAccess == .denied {
                model.setup.openAutomationSettings()
            } else {
                await model.setup.requestFinderAccess()
                if model.setup.finderAccess == .denied { model.setup.openAutomationSettings() }
            }
        }
    }

    @objc private func repairExtension(_ sender: NSMenuItem) {
        Task { await model.setup.repairExtension() }
    }

    /// The access state can change in System Settings while Exopen is in the background.
    func menuWillOpen(_ menu: NSMenu) {
        Task { await model.setup.refresh() }
    }

    private func addSection(_ title: String, apps: [AppDescriptor], to menu: NSMenu) {
        let installed = apps.filter(model.isInstalled)
        guard !installed.isEmpty else { return }
        menu.addItem(.sectionHeader(title: title))
        for app in installed {
            menu.addItem(item(app.name, action: .app(app.id), icon: model.icon(for: app)))
        }
    }

    private func item(_ title: String, action: ActionID, icon: NSImage?) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(performAction(_:)), keyEquivalent: "")
        item.target = self
        item.tag = actions.count
        item.image = icon
        actions.append(action)
        return item
    }

    @objc private func performAction(_ sender: NSMenuItem) {
        guard actions.indices.contains(sender.tag) else { return }
        let action = actions[sender.tag]
        Task { await performer.perform(action) }
    }
}
