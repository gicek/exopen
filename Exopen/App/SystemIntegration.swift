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
    static func setEnabled(_ enabled: Bool) async -> Bool {
        let identifier = bundleIdentifier
        let election = enabled ? "use" : "ignore"
        let status = await Task.detached { () -> Int32 in
            let process = Process()
            process.executableURL = URL(filePath: "/usr/bin/pluginkit")
            process.arguments = ["-e", election, "-i", identifier]
            do {
                try process.run()
                process.waitUntilExit()
                return process.terminationStatus
            } catch {
                return -1
            }
        }.value
        if status != 0 { logger.error("pluginkit exited with \(status)") }
        return status == 0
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
