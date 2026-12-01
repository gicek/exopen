import AppKit
import ExopenCore
import ExopenPlatform
import Observation
import os

/// The app's state: the settings, saved on every change, and which catalog apps are installed.
@MainActor
@Observable
final class AppModel {
    static let logger = Logger(subsystem: "com.gicek.exopen", category: "app")

    var settings: ExopenSettings {
        didSet {
            guard settings != oldValue else { return }
            // @Observable turns this property into storage behind a computed property, so assigning here
            // runs didSet again: assign only when the rule changes something, and let that pass save.
            var adjusted = settings
            adjusted.includeNewDefaults(comparedTo: oldValue)
            if adjusted != settings {
                settings = adjusted
                return
            }
            store.save(settings)
            settingsDidChange?(oldValue)
        }
    }

    private(set) var installed: InstalledApps
    /// Installed editions of apps with several bundle identifiers; each becomes its own catalog entry.
    private(set) var editions: InstalledEditions
    /// Installed apps that look like terminals or editors but aren't in the catalog.
    private(set) var discovered: [DiscoveredApp] = []
    /// `false` in unsigned builds: settings then live in the app's own defaults, out of the Finder
    /// extension's reach, and the extension can't send paths.
    let hasAppGroup: Bool
    let requestToken: String

    /// Finder access and the Finder extension.
    let setup = SetupStatus()

    @ObservationIgnored var settingsDidChange: ((_ old: ExopenSettings) -> Void)?
    @ObservationIgnored private let store: SettingsStore

    /// The model on the app group's settings.
    convenience init() {
        let groupStore = SettingsStore(appGroupIn: .main)
        if groupStore == nil {
            Self.logger.warning("No app group; the Finder extension can't read settings. Sign with a team to fix.")
        }
        self.init(store: groupStore ?? SettingsStore(defaults: .standard), hasAppGroup: groupStore != nil)
    }

    /// The model on any store; tests pass one on a throwaway defaults suite.
    init(store: SettingsStore, hasAppGroup: Bool) {
        self.store = store
        self.hasAppGroup = hasAppGroup
        #if DEBUG
        // `make fresh` launches with -ExopenResetSettings YES: the app group container is closed to other
        // processes, so only the app can clear it.
        if UserDefaults.standard.bool(forKey: "ExopenResetSettings") {
            Self.logger.notice("Resetting settings (ExopenResetSettings)")
            store.reset()
        }
        #endif
        requestToken = store.ensureRequestToken()

        let loaded: ExopenSettings
        if let saved = store.load() {
            loaded = saved
        } else {
            let builtIn = InstalledApps(catalog: Catalog())
            loaded = .initial { builtIn.contains($0) }
            store.save(loaded)
        }
        settings = loaded
        let editions = InstalledEditions.scan(Catalog(settings: loaded).apps)
        self.editions = editions
        installed = InstalledApps(catalog: Catalog(settings: loaded, editions: editions))
    }

    var catalog: Catalog { Catalog(settings: settings, editions: editions) }

    func refreshInstalledApps() {
        editions = InstalledEditions.scan(Catalog(settings: settings).apps)
        installed = InstalledApps(catalog: catalog)
        AppIcons.shared.removeAll()
    }

    /// Scans the application folders in the background.
    func refreshDiscoveredApps() async {
        let catalog = catalog
        discovered = await Task.detached(priority: .utility) { AppDiscovery.scan(excluding: catalog) }.value
    }

    func isInstalled(_ app: AppDescriptor) -> Bool { installed.contains(app) }

    func icon(for app: AppDescriptor?, size: CGFloat = 16) -> NSImage? {
        guard let app else { return nil }
        // A custom app being added isn't in the snapshot yet.
        guard let url = installed.url(for: app) ?? (app.isCustom ? WorkspaceAppLocator().applicationURL(for: app) : nil) else {
            return nil
        }
        return AppIcons.shared.icon(forApplicationAt: url, size: size)
    }

    /// Installed apps of a kind, for pickers. The current choice stays listed even if it was removed, so
    /// the picker never shows a blank.
    func pickerApps(_ kind: AppKind, including selectedID: String?) -> [AppDescriptor] {
        catalog.apps(of: kind).filter { isInstalled($0) || $0.id == selectedID }
    }

    var commandTerminals: [AppDescriptor] {
        catalog.apps(of: .terminal).filter { $0.canRunCommands && isInstalled($0) }
    }

    func menuEntries() -> [MenuEntry] {
        MenuModel.entries(settings: settings, catalog: catalog, isInstalled: isInstalled)
    }

    // MARK: Editing

    func addCustomApp(_ app: AppDescriptor) {
        settings.customApps.append(app)
        settings.menuItems.append(.app(app.id))
        discovered.removeAll { app.bundleIdentifiers.contains($0.bundleIdentifier) }
        refreshInstalledApps()
    }

    func replaceCustomApp(_ app: AppDescriptor) {
        guard let index = settings.customApps.firstIndex(where: { $0.id == app.id }) else { return }
        settings.customApps[index] = app
        refreshInstalledApps()
    }

    func removeCustomApp(id: String) {
        settings.customApps.removeAll { $0.id == id }
        settings.menuItems.removeAll { $0 == .app(id) }
        settings.commands.removeAll { $0.terminalID == id }
        settings.menuItems.removeAll { action in
            if case .command(let commandID) = action { return settings.commands.allSatisfy { $0.id != commandID } }
            return false
        }
        if settings.defaultTerminalID == id { settings.defaultTerminalID = ExopenSettings().defaultTerminalID }
        if settings.defaultEditorID == id { settings.defaultEditorID = ExopenSettings().defaultEditorID }
        refreshInstalledApps()
    }

    func saveCommand(_ command: CommandAction) {
        if let index = settings.commands.firstIndex(where: { $0.id == command.id }) {
            settings.commands[index] = command
        } else {
            settings.commands.append(command)
            settings.menuItems.append(.command(command.id))
        }
    }

    func removeCommand(id: String) {
        settings.commands.removeAll { $0.id == id }
        settings.menuItems.removeAll { $0 == .command(id) }
    }
}
