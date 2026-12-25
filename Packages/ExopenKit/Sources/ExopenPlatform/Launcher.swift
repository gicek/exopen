import AppKit
import ExopenCore
import os

public enum LaunchFailure: Error, Sendable {
    /// Launch Services refused to open the app or its documents.
    case workspace(application: String, underlying: String)
    case script(ScriptFailure)
}

/// Carries out a ``LaunchPlan``.
@MainActor
public struct Launcher {
    private static let logger = Logger(subsystem: "com.gicek.exopen", category: "launch")

    public init() {}

    public func execute(_ plan: LaunchPlan) async throws(LaunchFailure) {
        switch plan {
        case .openDocuments(let application, let documents):
            Self.logger.info("Open \(documents.count) item(s) with \(application.lastPathComponent, privacy: .public)")
            // Allowed to prompt, Launch Services first asks Finder to resolve iCloud conflicts for a
            // document in iCloud Drive and waits without limit for an answer that may never come,
            // which also blocks every later open of this process. So the first attempt is silent, and
            // prompts (Gatekeeper's, say) are allowed only once that failed.
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            configuration.promptsUserIfNeeded = false
            do {
                do {
                    _ = try await NSWorkspace.shared.open(documents, withApplicationAt: application, configuration: configuration)
                } catch {
                    Self.logger.info("Silent open failed, retrying with prompts")
                    configuration.promptsUserIfNeeded = true
                    _ = try await NSWorkspace.shared.open(documents, withApplicationAt: application, configuration: configuration)
                }
            } catch {
                throw .workspace(application: application.lastPathComponent, underlying: error.localizedDescription)
            }

        case .launch(let application, let arguments, let newInstance):
            Self.logger.info("Launch \(application.lastPathComponent, privacy: .public) with \(arguments.count) argument(s)")
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            configuration.arguments = arguments
            configuration.createsNewApplicationInstance = newInstance
            do {
                _ = try await NSWorkspace.shared.openApplication(at: application, configuration: configuration)
            } catch {
                throw .workspace(application: application.lastPathComponent, underlying: error.localizedDescription)
            }

        case .openURL(let url, let application):
            Self.logger.info("Open a \(url.scheme ?? "?", privacy: .public) URL with \(application.lastPathComponent, privacy: .public)")
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            do {
                _ = try await NSWorkspace.shared.open([url], withApplicationAt: application, configuration: configuration)
            } catch {
                throw .workspace(application: application.lastPathComponent, underlying: error.localizedDescription)
            }

        case .script(let scriptedApp, _, let commandLine):
            Self.logger.info("Run a command through \(scriptedApp.rawValue, privacy: .public)")
            do {
                try AppleScriptRunner.shared.run(TerminalScripts.runCommand(in: scriptedApp), arguments: [commandLine])
            } catch {
                throw .script(error)
            }
        }
    }
}
