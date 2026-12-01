import Foundation

/// One item of the Finder menu or the menu bar "Open With" menu, before localization.
public struct MenuEntry: Sendable, Equatable {
    public enum Title: Sendable, Equatable {
        /// "Open in <app name>".
        case openIn(String)
        /// A command's own name.
        case command(String)
        case copyPath
    }

    public var action: ActionID
    public var title: Title
    /// The app whose icon the item shows; `nil` for Copy Path.
    public var app: AppDescriptor?
}

public enum MenuModel {
    /// The configured menu items that can run right now: unknown ids and apps that aren't installed are
    /// left out, as are duplicates (the default terminal listed both as itself and as "default").
    public static func entries(
        settings: ExopenSettings,
        catalog: Catalog,
        isInstalled: (AppDescriptor) -> Bool
    ) -> [MenuEntry] {
        var entries: [MenuEntry] = []
        var seenApps = Set<String>()

        for action in settings.menuItems {
            guard let resolved = try? catalog.resolve(action, settings: settings) else { continue }
            switch resolved {
            case .open(let app):
                guard isInstalled(app), seenApps.insert(app.id).inserted else { continue }
                entries.append(MenuEntry(action: action, title: .openIn(app.name), app: app))
            case .run(let command, let terminal):
                guard isInstalled(terminal) else { continue }
                entries.append(MenuEntry(action: action, title: .command(command.name), app: terminal))
            case .copyPath:
                continue
            }
        }
        if settings.showsCopyPath {
            entries.append(MenuEntry(action: .copyPath, title: .copyPath, app: nil))
        }
        return entries
    }

    /// Everything that can be put in the menu, for the settings list: every installed app, then the
    /// commands.
    public static func availableActions(catalog: Catalog, isInstalled: (AppDescriptor) -> Bool) -> [ActionID] {
        catalog.apps.filter(isInstalled).map { .app($0.id) } + catalog.commands.map { .command($0.id) }
    }
}

/// The text Copy Path puts on the pasteboard: one path per line.
public enum PathFormatter {
    public static func clipboardString(for urls: [URL], escaped: Bool) -> String {
        urls.map { escaped ? ShellQuoting.escape($0.path) : $0.path }.joined(separator: "\n")
    }
}
