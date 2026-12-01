import Foundation

/// The two kinds of app Exopen opens. The kind decides what an app receives from a Finder selection.
public enum AppKind: String, Codable, Sendable, CaseIterable {
    /// Receives one directory: the selected folder, or the folder that contains the selected file.
    case terminal
    /// Receives every selected item, or the current folder when nothing is selected.
    case editor
}

/// How Exopen starts an app with a set of targets.
///
/// Every case keeps paths as separate values all the way to the launched process: no case builds a shell
/// string or AppleScript source from a path.
public enum LaunchRecipe: Codable, Sendable, Hashable {
    /// Hands the targets to the app as documents, like dropping them on its Dock icon (`open -a App path`).
    /// Right for any app that accepts folders as documents, which is most terminals and editors.
    case documents
    /// Starts the app with command-line arguments expanded from a template (`open -na App --args …`).
    /// See ``ArgumentTemplate`` for the placeholders. Arguments only reach a newly started process, so
    /// recipes for apps that are usually running set `newInstance`.
    case arguments(template: [String], newInstance: Bool)
    /// Drives the app through one of Exopen's built-in AppleScript integrations, for apps whose command
    /// line can't run a command in a new window (Terminal, iTerm2).
    case script(ScriptedApp)
    /// Opens a URL with the app, for apps that take a project through their URL scheme (agent apps such as
    /// `codex://threads/new?path={dir}`). See ``URLTemplate``; values are percent-encoded.
    case url(template: String)
}

/// The AppleScript integrations Exopen ships. Scripts are fixed source in ExopenPlatform; values reach
/// them as Apple event parameters, never as source text.
public enum ScriptedApp: String, Codable, Sendable, CaseIterable {
    case terminal
    case iTerm
}

/// One app Exopen can open: built in (``BuiltInCatalog``) or added by the user.
///
/// Adding support for a new terminal or editor means adding one of these, nothing else: the menus, the
/// settings and the launcher all work from descriptors.
public struct AppDescriptor: Codable, Sendable, Hashable, Identifiable {
    /// Stable identifier, stored in settings. Built-in apps use a short lowercase name, custom apps
    /// ``AppDescriptor/customIDPrefix`` followed by a UUID.
    public var id: String
    /// Display name, used in menus as "Open in <name>".
    public var name: String
    public var kind: AppKind
    /// Bundle identifiers in order of preference; the first installed one is used. Several entries cover
    /// editions of one app (stable and preview, community and ultimate).
    public var bundleIdentifiers: [String]
    /// Used when no bundle identifier resolves, for custom apps that have none.
    public var applicationPath: String?
    /// How to open the targets.
    public var open: LaunchRecipe
    /// How to run a command in a new window at a directory. Terminals only; `nil` means the terminal
    /// can't run commands (see ``CommandAction``).
    public var runCommand: LaunchRecipe?

    public static let customIDPrefix = "custom."

    public init(
        id: String,
        name: String,
        kind: AppKind,
        bundleIdentifiers: [String],
        applicationPath: String? = nil,
        open: LaunchRecipe = .documents,
        runCommand: LaunchRecipe? = nil
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.bundleIdentifiers = bundleIdentifiers
        self.applicationPath = applicationPath
        self.open = open
        self.runCommand = runCommand
    }

    public var isCustom: Bool { id.hasPrefix(Self.customIDPrefix) }
    public var canRunCommands: Bool { kind == .terminal && runCommand != nil }
}

/// A user-defined menu item that runs a shell command in a terminal, at the selected directory.
/// This is how terminal editors and tools are opened: Neovim, Helix, lazygit, coding agents.
public struct CommandAction: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var name: String
    /// The ``AppDescriptor/id`` of a terminal that can run commands.
    public var terminalID: String
    /// Shell command line, run by the user's login shell. `{paths}`, `{path}` and `{dir}` insert the
    /// selection, shell-quoted (see ``CommandTemplate``).
    public var command: String

    public init(id: String = UUID().uuidString, name: String, terminalID: String, command: String) {
        self.id = id
        self.name = name
        self.terminalID = terminalID
        self.command = command
    }
}
