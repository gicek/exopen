import AppKit
import FinderSync
import os
import ServiceManagement

/// The Finder Sync extension's state, and the ways to turn it on.
@MainActor
enum FinderExtension {
    private static let logger = Logger(subsystem: "com.gicek.exopen", category: "finder-extension")

    static var bundleIdentifier: String {
        (Bundle.main.bundleIdentifier ?? "com.gicek.exopen") + ".FinderExtension"
    }

    static var isEnabled: Bool { FIFinderSyncController.isExtensionEnabled }

    /// The extension executable inside this copy of Exopen, symlinks resolved as the kernel reports paths.
    private static var executablePath: String? {
        Bundle.main.builtInPlugInsURL?
            .appending(path: "ExopenFinderExtension.appex/Contents/MacOS/ExopenFinderExtension")
            .resolvingSymlinksInPath().path
    }

    /// The running processes of this copy's extension. While the extension is on, Finder keeps one
    /// running; none means Finder has dropped it.
    static func runningProcesses() -> [pid_t] {
        guard let executablePath else { return [] }
        let capacity = Int(proc_listallpids(nil, 0)) + 64
        var pids = [pid_t](repeating: 0, count: capacity)
        let count = Int(proc_listallpids(&pids, Int32(capacity * MemoryLayout<pid_t>.size)))
        var buffer = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        return pids.prefix(max(count, 0)).filter { pid in
            guard pid > 0 else { return false }
            let length = Int(proc_pidpath(pid, &buffer, UInt32(buffer.count)))
            return length > 0 && String(decoding: buffer.prefix(length), as: UTF8.self) == executablePath
        }
    }

    /// Turns the extension on or off with pluginkit, the same switch System Settings flips. The settings
    /// pane for it has moved between macOS versions; this works on all of them.
    ///
    /// Turning it on registers this copy's extension first. Launch Services normally has done that, but an
    /// extension removed from the registry (`pluginkit -r`) isn't put back by opening the app: it can't be
    /// turned on then, and System Settings doesn't list it either.
    static func setEnabled(_ enabled: Bool) async -> Bool {
        if enabled { await register() }
        return await pluginkit(["-e", enabled ? "use" : "ignore", "-i", bundleIdentifier]).succeeded
    }

    /// Adds this copy's extension to the registry unless it is there. pluginkit reports success before the
    /// registry has it, and the first attempt after a removal sometimes adds nothing, so this checks and
    /// tries again.
    private static func register() async {
        guard let appex = Bundle.main.builtInPlugInsURL?.appending(path: "ExopenFinderExtension.appex").path else { return }
        for attempt in 0..<4 {
            // -A -D: every version and copy, whether elected or not.
            if await pluginkit(["-m", "-v", "-A", "-D", "-i", bundleIdentifier]).output.contains(appex) {
                if attempt > 0 { logger.notice("Registered the Finder extension") }
                return
            }
            _ = await pluginkit(["-a", appex])
            try? await Task.sleep(for: .milliseconds(300))
        }
        logger.error("The Finder extension isn't in the registry after adding it")
    }

    private static func pluginkit(_ arguments: [String]) async -> (succeeded: Bool, output: String) {
        let result = await Task.detached { () -> (Int32, String) in
            let process = Process()
            let pipe = Pipe()
            process.executableURL = URL(filePath: "/usr/bin/pluginkit")
            process.arguments = arguments
            process.standardOutput = pipe
            do {
                try process.run()
                let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                process.waitUntilExit()
                return (process.terminationStatus, output)
            } catch {
                return (-1, "")
            }
        }.value
        if result.0 != 0 { logger.error("pluginkit \(arguments[0], privacy: .public) exited with \(result.0)") }
        return (result.0 == 0, result.1)
    }

    static func showSystemSettings() {
        FIFinderSyncController.showExtensionManagementInterface()
    }
}

/// Launch at login through SMAppService: the app itself is the login item, no helper needed.
@MainActor
enum LoginItem {
    static var status: SMAppService.Status { SMAppService.mainApp.status }

    static func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }

    static func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
