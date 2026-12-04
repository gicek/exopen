import AppKit
import ExopenPlatform
import Observation
import os

/// What Exopen needs from the system, and its current state.
///
/// Setup is complete once the Finder extension is on: the context menu and toolbar button need nothing
/// else. Finder access (Apple events) only serves the menu bar and shortcuts, so it isn't
/// part of setup: macOS asks for it the first time one of those is used, and the menu bar offers it.
@MainActor
@Observable
final class SetupStatus {
    /// `nil` until first checked.
    private(set) var finderAccess: AutomationPermission?
    private(set) var extensionEnabled = FinderExtension.isEnabled
    /// Whether Finder is running the extension. Finder doesn't restart an extension whose process was
    /// killed (force quitting Exopen's process group does that): it stays on, but out of Finder's menus.
    private(set) var extensionRunning = !FinderExtension.runningProcesses().isEmpty
    private(set) var isEnablingExtension = false

    var isComplete: Bool { extensionEnabled }
    var hasFinderAccess: Bool { finderAccess == .granted }
    var extensionNeedsRepair: Bool { extensionEnabled && !extensionRunning }

    @ObservationIgnored private let logger = Logger(subsystem: "com.gicek.exopen", category: "finder-extension")
    @ObservationIgnored private var exitWatchers: [pid_t: any DispatchSourceProcess] = [:]
    @ObservationIgnored private var automaticRepairs: [Date] = []

    /// Re-reads both states without prompting. Called when the app becomes active, since both are changed
    /// in System Settings.
    func refresh() async {
        refreshExtension()
        finderAccess = await AutomationPermission.check(bundleIdentifier: FinderSelection.finderBundleIdentifier, ask: false)
    }

    private func refreshExtension() {
        extensionEnabled = FinderExtension.isEnabled
        let processes = FinderExtension.runningProcesses()
        extensionRunning = !processes.isEmpty
        watch(processes)
    }

    // MARK: Repair

    /// What turning the extension off and on in System Settings does: Finder forgets it and loads it again.
    func repairExtension() async {
        logger.notice("Repairing the Finder extension")
        isEnablingExtension = true
        defer { isEnablingExtension = false }
        _ = await FinderExtension.setEnabled(false)
        try? await Task.sleep(for: .seconds(1))
        _ = await FinderExtension.setEnabled(true)
        await waitForExtension()
    }

    /// Repairs a dropped extension without asking, at most twice in ten minutes, so a system that keeps
    /// dropping it doesn't get a repair loop.
    func repairIfNeeded() async {
        refreshExtension()
        automaticRepairs.removeAll { $0.timeIntervalSinceNow < -600 }
        guard extensionNeedsRepair, automaticRepairs.count < 2 else { return }
        automaticRepairs.append(.now)
        await repairExtension()
    }

    /// Watches the extension's processes. When one exits, Finder usually starts it again (it does after a
    /// Finder relaunch); if it hasn't after a few seconds, the extension was dropped.
    private func watch(_ processes: [pid_t]) {
        for pid in processes where exitWatchers[pid] == nil {
            let source = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .main)
            source.setEventHandler { [weak self] in
                Task { @MainActor in await self?.extensionProcessExited(pid) }
            }
            source.resume()
            exitWatchers[pid] = source
        }
    }

    private func extensionProcessExited(_ pid: pid_t) async {
        exitWatchers.removeValue(forKey: pid)?.cancel()
        try? await Task.sleep(for: .seconds(5))
        await repairIfNeeded()
    }

    /// pluginkit returns before Finder has loaded the extension.
    private func waitForExtension() async {
        for _ in 0..<25 {
            refreshExtension()
            if extensionEnabled && extensionRunning { return }
            try? await Task.sleep(for: .milliseconds(200))
        }
    }

    /// Shows macOS's consent prompt for controlling Finder, if the user hasn't answered it yet.
    func requestFinderAccess() async {
        finderAccess = await AutomationPermission.check(bundleIdentifier: FinderSelection.finderBundleIdentifier, ask: true)
    }

    func openAutomationSettings() {
        NSWorkspace.shared.open(AutomationPermission.settingsURL)
    }

    func disableExtension() async {
        isEnablingExtension = true
        defer { isEnablingExtension = false }
        _ = await FinderExtension.setEnabled(false)
        for _ in 0..<10 where FinderExtension.isEnabled {
            try? await Task.sleep(for: .milliseconds(200))
        }
        refreshExtension()
    }

    /// Turns the Finder extension on; falls back to the system's extension settings if that didn't work.
    /// Without the fallback when nobody asked: the first launch turns it on by itself, and the setup guide
    /// shows the switch for a second try.
    func enableExtension(showsSystemSettingsOnFailure: Bool = true) async {
        isEnablingExtension = true
        defer { isEnablingExtension = false }
        _ = await FinderExtension.setEnabled(true)
        await waitForExtension()
        if !extensionEnabled && showsSystemSettingsOnFailure { FinderExtension.showSystemSettings() }
    }
}
