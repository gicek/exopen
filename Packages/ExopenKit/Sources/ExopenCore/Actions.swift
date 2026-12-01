import Foundation

/// Something Exopen can do with a selection. Menu items, shortcuts and `exopen://` requests
/// all name one of these.
public enum ActionID: Hashable, Sendable {
    /// Open in the default terminal, whichever it currently is.
    case defaultTerminal
    /// Open in the default editor, whichever it currently is.
    case defaultEditor
    case copyPath
    /// Open in a specific app, by ``AppDescriptor/id``.
    case app(String)
    /// Run a ``CommandAction``, by id.
    case command(String)
}

extension ActionID: RawRepresentable, Codable {
    public init?(rawValue: String) {
        switch rawValue {
        case "terminal": self = .defaultTerminal
        case "editor": self = .defaultEditor
        case "copy-path": self = .copyPath
        default:
            if let id = rawValue.dropPrefix("app:"), !id.isEmpty {
                self = .app(id)
            } else if let id = rawValue.dropPrefix("command:"), !id.isEmpty {
                self = .command(id)
            } else {
                return nil
            }
        }
    }

    public var rawValue: String {
        switch self {
        case .defaultTerminal: "terminal"
        case .defaultEditor: "editor"
        case .copyPath: "copy-path"
        case .app(let id): "app:\(id)"
        case .command(let id): "command:\(id)"
        }
    }

    public init(from decoder: any Decoder) throws {
        let rawValue = try decoder.singleValueContainer().decode(String.self)
        guard let action = ActionID(rawValue: rawValue) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Unknown action \(rawValue)"))
        }
        self = action
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

extension String {
    func dropPrefix(_ prefix: String) -> String? {
        hasPrefix(prefix) ? String(dropFirst(prefix.count)) : nil
    }
}

/// The installed editions of catalog apps that have several bundle identifiers, with the names they are
/// installed under ("Zed Preview"). Collected by ExopenPlatform; Core only uses it.
public struct InstalledEditions: Sendable, Equatable {
    /// Bundle identifier → name of the installed app.
    public var names: [String: String]

    public init(names: [String: String] = [:]) {
        self.names = names
    }

    public static let none = InstalledEditions()
}

/// All apps Exopen can open: the built-in catalog plus the user's custom apps.
///
/// An app with several bundle identifiers normally stands for whichever edition is installed. When more
/// than one is installed, the catalog lists each: the app's own entry (the preferred edition, first in
/// `bundleIdentifiers`) and one entry per other edition, with id `<app id>@<bundle identifier>`.
public struct Catalog: Sendable {
    public static let editionSeparator: Character = "@"

    public let apps: [AppDescriptor]
    public let commands: [CommandAction]
    private let appsByID: [String: AppDescriptor]
    private let editionNames: [String: String]

    public init(
        builtIn: [AppDescriptor] = BuiltInCatalog.all,
        custom: [AppDescriptor] = [],
        commands: [CommandAction] = [],
        editions: InstalledEditions = .none
    ) {
        // Custom apps can't shadow built-in ones: on an id clash the built-in entry wins.
        var seen = Set<String>()
        let base = (builtIn + custom).filter { seen.insert($0.id).inserted }
        appsByID = Dictionary(uniqueKeysWithValues: base.map { ($0.id, $0) })
        editionNames = editions.names
        self.commands = commands
        apps = base.flatMap { app in
            let installed = app.bundleIdentifiers.filter { editions.names[$0] != nil }
            guard installed.count > 1 else { return [app] }
            return [app] + installed.dropFirst().map { Self.edition(of: app, bundleIdentifier: $0, names: editions.names) }
        }
    }

    public init(settings: ExopenSettings, editions: InstalledEditions = .none) {
        self.init(custom: settings.customApps, commands: settings.commands, editions: editions)
    }

    /// The app with this id. Edition ids resolve whether or not the edition was listed, so saved settings
    /// keep working in a catalog built without edition information (or after the other edition is gone).
    public func app(id: String) -> AppDescriptor? {
        if let app = appsByID[id] { return app }
        guard let separator = id.firstIndex(of: Self.editionSeparator),
              let base = appsByID[String(id[..<separator])] else { return nil }
        let bundleIdentifier = String(id[id.index(after: separator)...])
        guard base.bundleIdentifiers.dropFirst().contains(bundleIdentifier) else { return nil }
        return Self.edition(of: base, bundleIdentifier: bundleIdentifier, names: editionNames)
    }

    public func apps(of kind: AppKind) -> [AppDescriptor] { apps.filter { $0.kind == kind } }
    public func command(id: String) -> CommandAction? { commands.first { $0.id == id } }

    /// Whether a bundle identifier belongs to any app in the catalog.
    public func contains(bundleIdentifier: String) -> Bool {
        appsByID.values.contains { $0.bundleIdentifiers.contains(bundleIdentifier) }
    }

    static func edition(of app: AppDescriptor, bundleIdentifier: String, names: [String: String]) -> AppDescriptor {
        var edition = app
        edition.id = "\(app.id)\(editionSeparator)\(bundleIdentifier)"
        edition.bundleIdentifiers = [bundleIdentifier]
        edition.applicationPath = nil
        // Editions installed under the same name as the app need something to tell them apart.
        if let name = names[bundleIdentifier], name != app.name {
            edition.name = name
        } else {
            edition.name = "\(app.name) (\(bundleIdentifier))"
        }
        return edition
    }
}

/// What an ``ActionID`` comes down to once defaults and ids are looked up.
public enum ResolvedAction: Equatable, Sendable {
    case open(AppDescriptor)
    case run(CommandAction, in: AppDescriptor)
    case copyPath
}

public enum ActionError: Error, Equatable, Sendable {
    case noDefault(AppKind)
    case unknownApp(String)
    case unknownCommand(String)
    case notInstalled(appName: String)
    case commandsNotSupported(terminalName: String)
    case invalidTemplate(TemplateError)
    /// A URL template that doesn't expand to a URL.
    case invalidURL(String)
}

extension Catalog {
    public func resolve(_ action: ActionID, settings: ExopenSettings) throws(ActionError) -> ResolvedAction {
        switch action {
        case .copyPath:
            return .copyPath
        case .defaultTerminal:
            guard let id = settings.defaultTerminalID else { throw .noDefault(.terminal) }
            return .open(try app(withID: id))
        case .defaultEditor:
            guard let id = settings.defaultEditorID else { throw .noDefault(.editor) }
            return .open(try app(withID: id))
        case .app(let id):
            return .open(try app(withID: id))
        case .command(let id):
            guard let command = command(id: id) else { throw .unknownCommand(id) }
            let terminal = try app(withID: command.terminalID)
            guard terminal.canRunCommands else { throw .commandsNotSupported(terminalName: terminal.name) }
            return .run(command, in: terminal)
        }
    }

    private func app(withID id: String) throws(ActionError) -> AppDescriptor {
        guard let app = app(id: id) else { throw .unknownApp(id) }
        return app
    }
}
