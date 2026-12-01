import AppKit
import ExopenCore
import ExopenPlatform
import os

/// Runs actions: works out the targets, plans the launch and carries it out. Every entry point (menus,
/// shortcuts, `exopen://` requests) ends up here.
@MainActor
final class ActionPerformer {
    private static let logger = Logger(subsystem: "com.gicek.exopen", category: "action")
    private let model: AppModel

    init(model: AppModel) {
        self.model = model
    }

    /// Performs the action on `paths`, or on the Finder selection when `paths` is `nil`.
    func perform(_ action: ActionID, paths: [URL]? = nil) async {
        Self.logger.info("Perform \(action.rawValue, privacy: .public)")
        do {
            let resolved = try model.catalog.resolve(action, settings: model.settings)
            let selection = try paths ?? FinderSelection.current()
            let targets = Targets(selection: selection, fallback: FinderSelection.desktop)
            let planner = LaunchPlanner(locator: WorkspaceAppLocator(), shell: LoginShell.path)

            switch resolved {
            case .copyPath:
                let text = PathFormatter.clipboardString(for: targets.items, escaped: model.settings.escapesCopiedPaths)
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
            case .open(let app):
                try await Launcher().execute(planner.plan(opening: app, targets: targets))
            case .run(let command, let terminal):
                try await Launcher().execute(planner.plan(running: command, in: terminal, targets: targets))
            }
        } catch {
            Self.logger.error("\(action.rawValue, privacy: .public) failed: \(String(describing: error), privacy: .public)")
            ErrorPresenter.present(error)
        }
    }

    /// Handles an `exopen://` URL.
    func handle(_ url: URL) {
        guard let request = ExopenRequest(url: url) else {
            Self.logger.error("Ignored a malformed request")
            return
        }
        guard request.authorization(expectedToken: model.requestToken) == .allowed else {
            // Not shown to the user: a request like this comes from outside Exopen.
            Self.logger.error("Ignored a request with paths and without a valid token")
            return
        }
        Task {
            await perform(request.action, paths: request.paths.isEmpty ? nil : request.fileURLs)
        }
    }
}
