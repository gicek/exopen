import AppKit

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
    let delegate = AppDelegate()
    application.delegate = delegate
    withExtendedLifetime(delegate) {
        application.run()
    }
}
