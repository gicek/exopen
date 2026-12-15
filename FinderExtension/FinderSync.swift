import AppKit
import ExopenCore
import ExopenPlatform
import FinderSync
import os

/// The Finder Sync extension: the context menu and the toolbar button.
///
/// It runs sandboxed and does no launching itself. Each menu item sends an `exopen://` request carrying
/// the selected paths and the app group's request token to the main app, which does the work. Copy Path
/// is the exception: the pasteboard is available here, so it happens in place.
///
/// FIFinderSync isn't main-actor isolated, so this class only forwards to ``FinderMenuController``, which
/// is, passing plain values.
final class FinderSync: FIFinderSync {
    override init() {
        super.init()
        onMainThread { FinderMenuController.shared.start() }
    }

    override var toolbarItemName: String { "Exopen" }

    override var toolbarItemToolTip: String {
        String(localized: "Open this folder in a terminal or an editor")
    }

    override var toolbarItemImage: NSImage {
        // A vector template image drawn for the toolbar (Scripts/make_marks.py), 18 pt like the system's.
        let image = NSImage(resource: .toolbarIcon)
        image.size = NSSize(width: 18, height: 18)
        image.isTemplate = true
        return image
    }

    override func menu(for menuKind: FIMenuKind) -> NSMenu? {
        let isContextMenu = menuKind == .contextualMenuForItems || menuKind == .contextualMenuForContainer
        return onMainThread { FinderMenuController.shared.makeMenu(isContextMenu: isContextMenu) }
    }

    @objc func performMenuAction(_ sender: NSMenuItem) {
        let tag = sender.tag
        onMainThread { FinderMenuController.shared.perform(tag: tag) }
    }
}

@MainActor
final class FinderMenuController {
    static let shared = FinderMenuController()
    private nonisolated static let logger = Logger(subsystem: "com.gicek.exopen", category: "finder-sync")
    private let store = SettingsStore(appGroupIn: .main)
    /// The actions behind the last menu's items, by tag. Finder copies menu items and keeps only the title,
    /// tag and action, so the tag is how a click finds its action.
    private var menuActions: [ActionID] = []
    private var volumeObservers: [any NSObjectProtocol] = []

    func start() {
        guard volumeObservers.isEmpty else { return }
        if store == nil { Self.logger.error("No app group: settings and the request token are unavailable") }
        Self.watchMountedVolumes()
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification] {
            volumeObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { FinderMenuController.watchMountedVolumes() }
            })
        }
    }

    /// Every mounted volume's root, so the context menu shows up on external drives, disk images and network
    /// volumes too: Finder offers it only on a volume whose root is registered. Registering folders inside a
    /// volume instead of its root was tried and brings no menu. The toolbar button needs no registered folder.
    ///
    /// Finder draws the containing app's icon in the sidebar for every folder registered here (meant for a
    /// sync app's folder). The app's Info.plist names a drive symbol (`CFBundleSymbolName` in `project.yml`),
    /// which Finder draws instead, so the volumes still look like drives. Keep the two together.
    private static func watchMountedVolumes() {
        let volumes = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: [.skipHiddenVolumes]) ?? []
        FIFinderSyncController.default().directoryURLs = Set(volumes + [URL(filePath: "/")])
    }

    func makeMenu(isContextMenu: Bool) -> NSMenu? {
        let settings = store?.load() ?? ExopenSettings()
        let locator = WorkspaceAppLocator()
        var applicationURLs: [String: URL] = [:]
        let editions = InstalledEditions.scan(Catalog(settings: settings).apps)
        let entries = MenuModel.entries(settings: settings, catalog: Catalog(settings: settings, editions: editions)) { app in
            guard let url = locator.applicationURL(for: app) else { return false }
            applicationURLs[app.id] = url
            return true
        }
        guard !entries.isEmpty, !isContextMenu || settings.showsInContextMenu else { return nil }

        menuActions = entries.map(\.action)
        let items = entries.enumerated().map { index, entry in
            let item = NSMenuItem(title: entry.title.localized, action: #selector(FinderSync.performMenuAction(_:)), keyEquivalent: "")
            item.tag = index
            if settings.showsMenuIcons {
                if let app = entry.app, let url = applicationURLs[app.id] {
                    item.image = AppIcons.shared.icon(forApplicationAt: url)
                } else if entry.action == .copyPath {
                    item.image = AppIcons.copyPathSymbol()
                }
            }
            return item
        }

        let menu = NSMenu(title: "")
        if isContextMenu && settings.groupsInSubmenu {
            let submenu = NSMenu(title: "Exopen")
            items.forEach(submenu.addItem)
            let parent = NSMenuItem(title: "Exopen", action: nil, keyEquivalent: "")
            parent.submenu = submenu
            menu.addItem(parent)
        } else {
            items.forEach(menu.addItem)
        }
        return menu
    }

    func perform(tag: Int) {
        guard menuActions.indices.contains(tag) else { return }
        let action = menuActions[tag]
        let targets = Self.targetURLs()

        if action == .copyPath {
            guard !targets.isEmpty else { return }
            let escaped = store?.load()?.escapesCopiedPaths ?? false
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(PathFormatter.clipboardString(for: targets, escaped: escaped), forType: .string)
            return
        }

        // Without the token the main app would refuse the paths; asking it to read Finder's selection
        // instead gives nearly the same result.
        let token = store?.requestToken
        Self.send(ExopenRequest(action: action, paths: token == nil ? [] : targets.map(\.path), token: token))
    }

    /// The selected items; for the background of a window or the toolbar button without a selection, the
    /// window's folder.
    private static func targetURLs() -> [URL] {
        let controller = FIFinderSyncController.default()
        if let selected = controller.selectedItemURLs(), !selected.isEmpty { return selected }
        return controller.targetedURL().map { [$0] } ?? []
    }

    /// Opens the request with the Exopen.app this extension lives in, so a development build never talks
    /// to an installed copy or the other way round.
    private static func send(_ request: ExopenRequest) {
        let url = request.url
        guard let hostApp = hostApplicationURL else {
            NSWorkspace.shared.open(url, configuration: backgroundConfiguration())
            return
        }
        NSWorkspace.shared.open([url], withApplicationAt: hostApp, configuration: backgroundConfiguration()) { _, error in
            guard let error else { return }
            logger.error("Opening the request with the host app failed: \(error.localizedDescription, privacy: .public)")
            NSWorkspace.shared.open(url, configuration: backgroundConfiguration())
        }
    }

    /// Finder stays the active app; the launched terminal or editor activates itself.
    private nonisolated static func backgroundConfiguration() -> NSWorkspace.OpenConfiguration {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        return configuration
    }

    /// `…/Exopen.app` from `…/Exopen.app/Contents/PlugIns/ExopenFinderExtension.appex`.
    private static var hostApplicationURL: URL? {
        let url = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return url.pathExtension == "app" ? url : nil
    }
}

/// Finder calls the extension on the main thread; this makes that an isolation fact for the compiler,
/// and stays correct if a call ever arrives elsewhere.
private func onMainThread<T>(_ body: @MainActor () -> T) -> T {
    if Thread.isMainThread {
        return MainActor.assumeIsolated { UncheckedBox(value: body()) }.value
    }
    return DispatchQueue.main.sync { MainActor.assumeIsolated { UncheckedBox(value: body()) } }.value
}

/// Carries a main-thread result (an NSMenu) out of `assumeIsolated`, which wants a Sendable result. It
/// is only ever read on the main thread.
private struct UncheckedBox<T>: @unchecked Sendable {
    let value: T
}
