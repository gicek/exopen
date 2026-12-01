import AppKit
import ExopenCore

/// Finds installed apps through Launch Services. Safe to use from the sandboxed Finder extension.
public struct WorkspaceAppLocator: AppLocating {
    public init() {}

    public func applicationURL(for app: AppDescriptor) -> URL? {
        for identifier in app.bundleIdentifiers {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier) { return url }
        }
        if let path = app.applicationPath, FileManager.default.fileExists(atPath: path) {
            return URL(filePath: path, directoryHint: .isDirectory)
        }
        return nil
    }
}

/// A snapshot of which catalog apps are installed. Looking an app up costs a Launch Services query, so
/// menus and settings take a snapshot and work from it.
public struct InstalledApps: Sendable {
    private let urls: [String: URL]

    public init(catalog: Catalog, locator: some AppLocating = WorkspaceAppLocator()) {
        var urls: [String: URL] = [:]
        for app in catalog.apps {
            urls[app.id] = locator.applicationURL(for: app)
        }
        self.urls = urls
    }

    public func url(for app: AppDescriptor) -> URL? { urls[app.id] }
    public func contains(_ app: AppDescriptor) -> Bool { urls[app.id] != nil }
}

extension InstalledEditions {
    /// The installed editions of every app with more than one bundle identifier.
    public static func scan(_ apps: [AppDescriptor]) -> InstalledEditions {
        var names: [String: String] = [:]
        for app in apps where app.bundleIdentifiers.count > 1 {
            for identifier in app.bundleIdentifiers {
                guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier) else { continue }
                // The file name is the name people see in Finder and the Dock ("Zed Preview").
                names[identifier] = url.deletingPathExtension().lastPathComponent
            }
        }
        return InstalledEditions(names: names)
    }
}

/// Finds installed apps that look like terminals or editors and aren't in the catalog.
public enum AppDiscovery {
    /// Scans the application folders (and one level of subfolders, where JetBrains Toolbox and Setapp
    /// install). Reads every app's Info.plist, so call it off the main thread.
    public static func scan(excluding catalog: Catalog) -> [DiscoveredApp] {
        let fileManager = FileManager.default
        let roots = [URL(filePath: "/Applications"), URL.homeDirectory.appending(path: "Applications")]
        var bundles: [URL] = []
        for root in roots {
            for url in (try? fileManager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [] {
                if url.pathExtension == "app" {
                    bundles.append(url)
                } else if (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                    let nested = (try? fileManager.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? []
                    bundles += nested.filter { $0.pathExtension == "app" }
                }
            }
        }

        var seen = Set<String>()
        var found: [DiscoveredApp] = []
        for url in bundles {
            guard let info = NSDictionary(contentsOf: url.appending(path: "Contents/Info.plist")) as? [String: Any],
                  let identifier = info["CFBundleIdentifier"] as? String,
                  !catalog.contains(bundleIdentifier: identifier), seen.insert(identifier).inserted,
                  let kind = AppClassifier.kind(
                      bundleIdentifier: identifier, category: info["LSApplicationCategoryType"] as? String,
                      documentTypes: AppClassifier.documentTypes(fromInfo: info)
                  )
            else { continue }
            found.append(DiscoveredApp(
                bundleIdentifier: identifier, name: url.deletingPathExtension().lastPathComponent, path: url.path, kind: kind
            ))
        }
        return found.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

public enum LoginShell {
    /// The user's login shell from the user database, falling back to zsh, the macOS default.
    public static var path: String {
        if let entry = getpwuid(getuid()), let shell = entry.pointee.pw_shell {
            let path = String(cString: shell)
            if !path.isEmpty, FileManager.default.isExecutableFile(atPath: path) { return path }
        }
        return "/bin/zsh"
    }
}
