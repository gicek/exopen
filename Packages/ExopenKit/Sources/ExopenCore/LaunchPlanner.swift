import Foundation

/// What a file system item is, as far as choosing targets goes.
public enum ItemKind: Sendable, Equatable {
    case directory
    /// A file, or a package such as an `.app` bundle: opening a terminal "in" it means its folder.
    case file
    case missing
}

public protocol FileInspecting: Sendable {
    func kind(of url: URL) -> ItemKind
}

public struct LocalFileInspector: FileInspecting {
    public init() {}

    public func kind(of url: URL) -> ItemKind {
        guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]) else { return .missing }
        return values.isDirectory == true && values.isPackage != true ? .directory : .file
    }
}

/// The targets of an action: what terminals get (``directory``) and what editors get (``items``).
public struct Targets: Sendable, Equatable {
    public var directory: URL
    public var items: [URL]

    public init(directory: URL, items: [URL]) {
        self.directory = directory
        self.items = items
    }

    /// Targets from a Finder selection (or Finder's current folder as a one-item selection). Items that no
    /// longer exist are dropped; with none left, `fallback` (the Desktop) is used.
    public init(selection: [URL], fallback: URL, inspector: some FileInspecting = LocalFileInspector()) {
        let existing = selection.map(\.standardizedFileURL).compactMap { url -> (URL, ItemKind)? in
            let kind = inspector.kind(of: url)
            return kind == .missing ? nil : (url, kind)
        }
        guard let (first, kind) = existing.first else {
            self.init(directory: fallback, items: [fallback])
            return
        }
        self.init(directory: kind == .directory ? first : first.deletingLastPathComponent(), items: existing.map(\.0))
    }

    public func urls(for kind: AppKind) -> [URL] {
        kind == .terminal ? [directory] : items
    }
}

/// A launch, fully decided, for ExopenPlatform to carry out.
public enum LaunchPlan: Sendable, Equatable {
    /// Open `documents` with the app (`NSWorkspace.open(_:withApplicationAt:configuration:)`).
    case openDocuments(application: URL, documents: [URL])
    /// Start the app with arguments (`NSWorkspace.openApplication(at:configuration:)`).
    case launch(application: URL, arguments: [String], newInstance: Bool)
    /// Run a shell command line in a new window through a scripted terminal.
    case script(ScriptedApp, application: URL, commandLine: String)
    /// Open `url` with the app.
    case openURL(URL, application: URL)
}

public protocol AppLocating: Sendable {
    /// Where the app is installed, or `nil` if it isn't.
    func applicationURL(for app: AppDescriptor) -> URL?
}

/// Turns a resolved action and its targets into a ``LaunchPlan``. Pure: everything it depends on is
/// passed in, so every recipe is unit-tested without starting apps.
public struct LaunchPlanner: Sendable {
    public let locator: any AppLocating
    /// The user's login shell, for `{shell}`.
    public let shell: String

    public init(locator: any AppLocating, shell: String) {
        self.locator = locator
        self.shell = shell
    }

    public func plan(opening app: AppDescriptor, targets: Targets) throws(ActionError) -> LaunchPlan {
        let application = try locate(app)
        let urls = targets.urls(for: app.kind)
        switch app.open {
        case .documents:
            return .openDocuments(application: application, documents: urls)
        case .arguments(let template, let newInstance):
            let values = TemplateValues(directory: targets.directory.path, paths: urls.map(\.path), shell: shell)
            return .launch(application: application, arguments: try expand(template, values), newInstance: newInstance)
        case .script:
            // Scripts only run commands; opening a folder never needs one.
            return .openDocuments(application: application, documents: urls)
        case .url(let template):
            let values = TemplateValues(directory: targets.directory.path, paths: urls.map(\.path), shell: shell)
            let url: URL?
            do {
                url = try URLTemplate.expand(template, with: values)
            } catch {
                throw .invalidTemplate(error)
            }
            guard let url else { throw .invalidURL(template) }
            return .openURL(url, application: application)
        }
    }

    public func plan(running command: CommandAction, in terminal: AppDescriptor, targets: Targets) throws(ActionError) -> LaunchPlan {
        guard let recipe = terminal.runCommand else { throw .commandsNotSupported(terminalName: terminal.name) }
        let application = try locate(terminal)
        let paths = targets.items.map(\.path)
        let commandValues = TemplateValues(directory: targets.directory.path, paths: paths, shell: shell)
        let commandLine: String
        do {
            commandLine = try CommandTemplate.expand(command.command, with: commandValues)
        } catch {
            throw .invalidTemplate(error)
        }

        switch recipe {
        case .script(let scriptedApp):
            // Typed into a new shell, so it changes to the directory first.
            let line = "cd \(ShellQuoting.quote(targets.directory.path)) && \(commandLine)"
            return .script(scriptedApp, application: application, commandLine: line)
        case .arguments(let template, let newInstance):
            var values = commandValues
            values.command = commandLine
            return .launch(application: application, arguments: try expand(template, values), newInstance: newInstance)
        case .documents, .url:
            throw .commandsNotSupported(terminalName: terminal.name)
        }
    }

    private func locate(_ app: AppDescriptor) throws(ActionError) -> URL {
        guard let url = locator.applicationURL(for: app) else { throw .notInstalled(appName: app.name) }
        return url
    }

    private func expand(_ template: [String], _ values: TemplateValues) throws(ActionError) -> [String] {
        do {
            return try ArgumentTemplate.expand(template, with: values)
        } catch {
            throw .invalidTemplate(error)
        }
    }
}
