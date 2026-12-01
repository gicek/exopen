import AppKit
import Carbon
import ExopenCore

public enum ScriptFailure: Error, Sendable, Equatable {
    /// The user denied Exopen control of the app (Privacy & Security › Automation), error -1743.
    case notAuthorized(application: String)
    case failed(number: Int, message: String)
}

/// A fixed AppleScript and the handler Exopen calls in it.
public struct ScriptSource: Sendable, Hashable {
    /// Name of the controlled app, for error messages.
    let application: String
    let source: String
    /// Lowercase: AppleScript stores handler names in lowercase.
    let handler: String
}

/// Compiles each script once and calls its handler with string parameters passed as Apple event
/// descriptors. Values never become script source, so nothing in them can change what the script does.
///
/// NSAppleScript must be used from the main thread.
@MainActor
public final class AppleScriptRunner {
    public static let shared = AppleScriptRunner()
    private var compiled: [ScriptSource: NSAppleScript] = [:]

    @discardableResult
    public func run(_ script: ScriptSource, arguments: [String]) throws(ScriptFailure) -> NSAppleEventDescriptor {
        let appleScript = try compiledScript(script)
        let parameters = NSAppleEventDescriptor.list()
        for (index, argument) in arguments.enumerated() {
            parameters.insert(NSAppleEventDescriptor(string: argument), at: index + 1)
        }
        let event = NSAppleEventDescriptor(
            eventClass: AEEventClass(kASAppleScriptSuite),
            eventID: AEEventID(kASSubroutineEvent),
            targetDescriptor: nil,
            returnID: AEReturnID(kAutoGenerateReturnID),
            transactionID: AETransactionID(kAnyTransactionID)
        )
        event.setDescriptor(NSAppleEventDescriptor(string: script.handler), forKeyword: AEKeyword(keyASSubroutineName))
        event.setDescriptor(parameters, forKeyword: AEKeyword(keyDirectObject))

        var errorInfo: NSDictionary?
        let result = appleScript.executeAppleEvent(event, error: &errorInfo)
        if let errorInfo { throw Self.failure(from: errorInfo, application: script.application) }
        return result
    }

    private func compiledScript(_ script: ScriptSource) throws(ScriptFailure) -> NSAppleScript {
        if let cached = compiled[script] { return cached }
        guard let appleScript = NSAppleScript(source: script.source) else {
            throw .failed(number: 0, message: "The script could not be created.")
        }
        var errorInfo: NSDictionary?
        guard appleScript.compileAndReturnError(&errorInfo) else {
            throw Self.failure(from: errorInfo ?? [:], application: script.application)
        }
        compiled[script] = appleScript
        return appleScript
    }

    private static func failure(from info: NSDictionary, application: String) -> ScriptFailure {
        let number = info[NSAppleScript.errorNumber] as? Int ?? 0
        if number == Int(errAEEventNotPermitted) { return .notAuthorized(application: application) }
        let message = info[NSAppleScript.errorMessage] as? String ?? ""
        return .failed(number: number, message: message)
    }
}

/// The Terminal and iTerm2 integrations behind ``LaunchRecipe/script(_:)``.
enum TerminalScripts {
    static func runCommand(in app: ScriptedApp) -> ScriptSource {
        switch app {
        case .terminal: terminal
        case .iTerm: iTerm
        }
    }

    // A terminal that isn't running opens a window of its own when it starts; that window is used instead
    // of opening a second one.
    static let terminal = ScriptSource(application: "Terminal", source: """
        on run_command(commandLine)
            tell application id "com.apple.Terminal"
                set wasRunning to it is running
                activate
                if not wasRunning and (count of windows) > 0 then
                    do script commandLine in window 1
                else
                    do script commandLine
                end if
            end tell
        end run_command
        """, handler: "run_command")

    static let iTerm = ScriptSource(application: "iTerm2", source: """
        on run_command(commandLine)
            tell application id "com.googlecode.iterm2"
                set wasRunning to it is running
                activate
                if not wasRunning and (count of windows) > 0 then
                    set targetWindow to current window
                else
                    set targetWindow to (create window with default profile)
                end if
                tell current session of targetWindow to write text commandLine
            end tell
        end run_command
        """, handler: "run_command")
}
