import Foundation

/// Everything the user configures. Shared with the Finder extension through the app group, as one JSON
/// value so the two processes never see half an update.
///
/// Decoding is lenient: missing keys take their defaults, so older and newer versions read each other's
/// settings without losing the rest.
public struct ExopenSettings: Codable, Sendable, Equatable {
    public var defaultTerminalID: String?
    public var defaultEditorID: String?
    /// Items of the Finder menu, in order: specific apps and commands the user chose. The defaults are
    /// marked in Settings, not listed as items of their own.
    public var menuItems: [ActionID]
    public var showsCopyPath: Bool
    /// Exopen's items in Finder's context menu. The toolbar button's menu is shown either way.
    public var showsInContextMenu: Bool
    /// Groups the Finder context menu items in one "Exopen" submenu.
    public var groupsInSubmenu: Bool
    public var showsMenuIcons: Bool
    /// While files are dragged, a panel in the bottom-right corner offers the menu items as drop targets.
    public var showsDropPanel: Bool
    /// Copies paths backslash-escaped for the shell instead of as typed.
    public var escapesCopiedPaths: Bool
    public var showsMenuBarIcon: Bool
    /// Global shortcuts only work while Finder is the active app.
    public var shortcutsOnlyInFinder: Bool
    /// The setup guide was finished or closed; it then no longer opens by itself.
    public var completedOnboarding: Bool
    public var customApps: [AppDescriptor]
    public var commands: [CommandAction]

    public init(
        defaultTerminalID: String? = "terminal",
        defaultEditorID: String? = "textedit",
        menuItems: [ActionID] = [.app("terminal"), .app("textedit")],
        showsCopyPath: Bool = true,
        showsInContextMenu: Bool = true,
        groupsInSubmenu: Bool = false,
        showsMenuIcons: Bool = true,
        showsDropPanel: Bool = true,
        escapesCopiedPaths: Bool = false,
        showsMenuBarIcon: Bool = true,
        shortcutsOnlyInFinder: Bool = false,
        completedOnboarding: Bool = false,
        customApps: [AppDescriptor] = [],
        commands: [CommandAction] = []
    ) {
        self.defaultTerminalID = defaultTerminalID
        self.defaultEditorID = defaultEditorID
        self.menuItems = menuItems
        self.showsCopyPath = showsCopyPath
        self.showsInContextMenu = showsInContextMenu
        self.groupsInSubmenu = groupsInSubmenu
        self.showsMenuIcons = showsMenuIcons
        self.showsDropPanel = showsDropPanel
        self.escapesCopiedPaths = escapesCopiedPaths
        self.showsMenuBarIcon = showsMenuBarIcon
        self.shortcutsOnlyInFinder = shortcutsOnlyInFinder
        self.completedOnboarding = completedOnboarding
        self.customApps = customApps
        self.commands = commands
    }

    /// First-run settings: Terminal, and the first installed editor in catalog order.
    public static func initial(isInstalled: (AppDescriptor) -> Bool) -> ExopenSettings {
        var settings = ExopenSettings()
        settings.defaultEditorID = BuiltInCatalog.editors.first(where: isInstalled)?.id ?? "textedit"
        settings.menuItems = [settings.defaultTerminalID, settings.defaultEditorID].compactMap { $0.map(ActionID.app) }
        return settings
    }

    /// The most items the menu takes: keeps the context menu short and the drop panel on the screen. A
    /// longer list saved by an earlier version is kept as it is; it only takes no more.
    public static let maxMenuItems = 8

    public var canAddMenuItem: Bool { menuItems.count < Self.maxMenuItems }

    /// Adds an item at the end of the menu, unless it is listed already or the menu is full.
    @discardableResult
    public mutating func addMenuItem(_ action: ActionID) -> Bool {
        guard canAddMenuItem, !menuItems.contains(action) else { return false }
        menuItems.append(action)
        return true
    }

    /// Keeps a newly chosen default in the Finder menu. A default that is already listed changes nothing.
    /// Otherwise it takes the previous default's place, or goes at the end when that wasn't listed either,
    /// so choosing a terminal and an editor in the setup guide leaves exactly those two. A full menu
    /// (``maxMenuItems``) takes no new item at the end.
    public mutating func includeNewDefaults(comparedTo previous: ExopenSettings) {
        let changed = [(defaultTerminalID, previous.defaultTerminalID), (defaultEditorID, previous.defaultEditorID)]
        for case let (id?, old) in changed where id != old && !menuItems.contains(.app(id)) {
            if let old, let index = menuItems.firstIndex(of: .app(old)) {
                menuItems[index] = .app(id)
            } else {
                addMenuItem(.app(id))
            }
        }
    }

    private enum CodingKeys: String, CodingKey {
        case defaultTerminalID, defaultEditorID, menuItems, showsCopyPath, showsInContextMenu, groupsInSubmenu, showsMenuIcons, showsDropPanel
        case escapesCopiedPaths, showsMenuBarIcon, shortcutsOnlyInFinder, completedOnboarding, customApps, commands
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = ExopenSettings()
        func value<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            (try? container.decodeIfPresent(T.self, forKey: key)) ?? fallback
        }
        defaultTerminalID = value(.defaultTerminalID, defaults.defaultTerminalID)
        defaultEditorID = value(.defaultEditorID, defaults.defaultEditorID)
        // Items a newer version added and this one doesn't know are dropped, not the whole list.
        menuItems = value(.menuItems, [String]()).compactMap(ActionID.init(rawValue:))
        if !container.contains(.menuItems) { menuItems = defaults.menuItems }
        showsCopyPath = value(.showsCopyPath, defaults.showsCopyPath)
        showsInContextMenu = value(.showsInContextMenu, defaults.showsInContextMenu)
        groupsInSubmenu = value(.groupsInSubmenu, defaults.groupsInSubmenu)
        showsMenuIcons = value(.showsMenuIcons, defaults.showsMenuIcons)
        showsDropPanel = value(.showsDropPanel, defaults.showsDropPanel)
        escapesCopiedPaths = value(.escapesCopiedPaths, defaults.escapesCopiedPaths)
        showsMenuBarIcon = value(.showsMenuBarIcon, defaults.showsMenuBarIcon)
        shortcutsOnlyInFinder = value(.shortcutsOnlyInFinder, defaults.shortcutsOnlyInFinder)
        completedOnboarding = value(.completedOnboarding, defaults.completedOnboarding)
        customApps = value(.customApps, defaults.customApps)
        commands = value(.commands, defaults.commands)
    }
}

/// Reads and writes ``ExopenSettings`` and the request token in the shared defaults.
public final class SettingsStore: @unchecked Sendable {
    // UserDefaults is thread-safe; the class holds no other state.
    private let defaults: UserDefaults
    private static let settingsKey = "settings.v1"
    private static let tokenKey = "requestToken"

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// The store in the app group, or `nil` when the bundle has no usable app group (an unsigned build).
    public convenience init?(appGroupIn bundle: Bundle = .main) {
        guard let group = AppGroup.identifier(in: bundle), let defaults = UserDefaults(suiteName: group) else { return nil }
        self.init(defaults: defaults)
    }

    /// The saved settings, or `nil` before the first save.
    public func load() -> ExopenSettings? {
        guard let data = defaults.data(forKey: Self.settingsKey) else { return nil }
        return try? JSONDecoder().decode(ExopenSettings.self, from: data)
    }

    public func save(_ settings: ExopenSettings) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(settings) else { return }
        defaults.set(data, forKey: Self.settingsKey)
    }

    /// Removes the settings and the request token, as on a new Mac.
    public func reset() {
        defaults.removeObject(forKey: Self.settingsKey)
        defaults.removeObject(forKey: Self.tokenKey)
    }

    /// The secret that `exopen://` requests carrying paths must include. See ``ExopenRequest``.
    public var requestToken: String? {
        defaults.string(forKey: Self.tokenKey)
    }

    /// Returns the request token, creating it on first use. Only the main app calls this.
    public func ensureRequestToken() -> String {
        if let token = requestToken, token.count >= RequestToken.minimumLength { return token }
        let token = RequestToken.generate()
        defaults.set(token, forKey: Self.tokenKey)
        return token
    }
}

/// The app group identifier, from the `ExopenAppGroup` Info.plist key that the build fills in from the
/// signing team. Unsigned builds have no team and so no app group.
public enum AppGroup {
    public static let infoKey = "ExopenAppGroup"

    public static func identifier(in bundle: Bundle) -> String? {
        guard let identifier = bundle.object(forInfoDictionaryKey: infoKey) as? String else { return nil }
        return isUsable(identifier) ? identifier : nil
    }

    /// A team-prefixed identifier such as `ABCDE12345.com.gicek.exopen`. Without the team the prefix is
    /// missing and the sandbox would refuse the group.
    static func isUsable(_ identifier: String) -> Bool {
        let parts = identifier.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        return parts.count == 2 && parts[0].count == 10 && parts[0].allSatisfy { $0.isUppercase || $0.isNumber }
    }
}
