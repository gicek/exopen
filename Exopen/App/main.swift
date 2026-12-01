import AppKit
#if DEBUG
import ExopenCore
import ServiceManagement
#endif

// AppKit lifecycle rather than a SwiftUI App: Exopen is a menu bar agent whose settings window has to open
// from the status menu, from a relaunch and on first run, which NSWindow handles directly.
MainActor.assumeIsolated {
    let application = NSApplication.shared
    // As the host of the app tests, Exopen does nothing of its own: no settings read, no menu bar icon,
    // no Finder extension repair. The tests build what they need.
    if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
        application.run()
        return
    }
    #if DEBUG
    // `make reset` launches with -ExopenClearSettings YES before a release is installed: the app group
    // container is closed to other processes, so only Exopen can clear it. It also removes the login item,
    // which belongs to the bundle identifier, then quits without showing anything or saving new settings.
    if UserDefaults.standard.bool(forKey: "ExopenClearSettings") {
        SettingsStore(appGroupIn: .main)?.reset()
        // Written out before exit, which doesn't wait for preferences to reach the disk.
        if let group = AppGroup.identifier(in: .main) { UserDefaults(suiteName: group)?.synchronize() }
        try? SMAppService.mainApp.unregister()
        exit(0)
    }
    #endif
    let delegate = AppDelegate()
    application.delegate = delegate
    withExtendedLifetime(delegate) {
        application.run()
    }
}
