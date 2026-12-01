import ExopenCore
import Foundation

// Compiled into both the app and the Finder extension, so their menus read the same. Each target has these
// keys in its own string catalog.
extension MenuEntry.Title {
    var localized: String {
        switch self {
        case .openIn(let appName): String(localized: "Open in \(appName)")
        case .command(let name): name
        case .copyPath: String(localized: "Copy Path")
        }
    }
}
