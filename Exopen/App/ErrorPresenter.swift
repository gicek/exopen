import AppKit
import ExopenCore
import ExopenPlatform

/// Shows failed actions in an alert, with a way to fix them where there is one.
@MainActor
enum ErrorPresenter {
    static func present(_ error: any Error) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        let (message, detail, fix) = describe(error)
        alert.messageText = message
        alert.informativeText = detail
        alert.addButton(withTitle: String(localized: "OK"))
        if let fix { alert.addButton(withTitle: fix.title) }

        NSApp.activate()
        if alert.runModal() == .alertSecondButtonReturn { fix?.action() }
    }

    struct Fix {
        let title: String
        let action: @MainActor () -> Void
    }

    static let openSettings = Fix(title: String(localized: "Open Settings")) {
        (NSApp.delegate as? AppDelegate)?.showSettings()
    }

    static let openAutomationSettings = Fix(title: String(localized: "Open System Settings")) {
        NSWorkspace.shared.open(AutomationPermission.settingsURL)
    }

    static func describe(_ error: any Error) -> (message: String, detail: String, fix: Fix?) {
        switch error {
        case let error as ActionError:
            describe(error)
        case ScriptFailure.notAuthorized(let application):
            (
                String(localized: "Exopen isn’t allowed to control \(application)."),
                String(localized: "Allow it in System Settings › Privacy & Security › Automation."),
                openAutomationSettings
            )
        case ScriptFailure.failed(let number, let message), LaunchFailure.script(.failed(let number, let message)):
            (String(localized: "The script failed."), "\(message) (\(number))", nil)
        case LaunchFailure.script(let failure):
            describe(failure)
        case LaunchFailure.workspace(let application, let underlying):
            (String(localized: "\(application) could not be opened."), underlying, nil)
        default:
            (String(localized: "The action failed."), error.localizedDescription, nil)
        }
    }

    private static func describe(_ error: ActionError) -> (message: String, detail: String, fix: Fix?) {
        switch error {
        case .noDefault(.terminal):
            (String(localized: "No default terminal is set."), String(localized: "Choose one in Settings."), openSettings)
        case .noDefault(.editor):
            (String(localized: "No default editor is set."), String(localized: "Choose one in Settings."), openSettings)
        case .unknownApp, .unknownCommand:
            (String(localized: "This menu item no longer exists."), String(localized: "Check the menu items in Settings."), openSettings)
        case .notInstalled(let appName):
            (String(localized: "\(appName) is not installed."), String(localized: "Install it, or choose another app in Settings."), openSettings)
        case .commandsNotSupported(let terminalName):
            (String(localized: "\(terminalName) can’t run commands."), String(localized: "Choose another terminal for this command in Settings."), openSettings)
        case .invalidURL:
            (String(localized: "The launch settings of this app are invalid."), String(localized: "The URL template doesn’t make a valid URL."), openSettings)
        case .invalidTemplate(let templateError):
            (String(localized: "The launch settings of this app are invalid."), templateError.message, openSettings)
        }
    }
}

extension TemplateError {
    var message: String {
        switch self {
        case .unknownPlaceholder(let name): String(localized: "Unknown placeholder {\(name)}.")
        case .unbalancedBrace: String(localized: "A brace is not closed. Write {{ or }} for a literal brace.")
        case .listPlaceholderNotAlone: String(localized: "{paths} must be an argument on its own.")
        case .placeholderNotAllowed(let placeholder): String(localized: "{\(placeholder.rawValue)} can’t be used here.")
        }
    }
}
