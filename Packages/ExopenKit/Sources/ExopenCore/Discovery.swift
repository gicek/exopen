import Foundation
import UniformTypeIdentifiers

/// An installed app that looks like a terminal or an editor but isn't in the catalog, offered in Settings
/// so a new product works before the catalog knows it.
public struct DiscoveredApp: Sendable, Hashable, Identifiable {
    public var bundleIdentifier: String
    public var name: String
    public var path: String
    /// The kind Exopen guesses; the user confirms it when adding the app.
    public var kind: AppKind

    public var id: String { bundleIdentifier }

    public init(bundleIdentifier: String, name: String, path: String, kind: AppKind) {
        self.bundleIdentifier = bundleIdentifier
        self.name = name
        self.path = path
        self.kind = kind
    }

    /// A custom app for this one, opened with documents: what nearly every discovered app accepts.
    public func descriptor() -> AppDescriptor {
        AppDescriptor(
            id: AppDescriptor.customIDPrefix + UUID().uuidString, name: name, kind: kind,
            bundleIdentifiers: [bundleIdentifier], applicationPath: path
        )
    }
}

/// Decides from an app's declared document types whether it is a terminal or an editor.
///
/// macOS has no "terminal" or "code editor" category, so this goes by what the app claims to open:
/// - a terminal claims the Shell role, or the Editor role for shell scripts or Unix executables;
/// - an editor claims the Editor role for source code or folders, or is a developer tool (by its
///   `LSApplicationCategoryType`) that opens folders or edits text.
///
/// Browsers, office suites, note apps and utilities open source files or folders only as viewers outside
/// the developer tools category, and are left out. Apple's own apps are left out too; the useful ones are
/// in the catalog already.
public enum AppClassifier {
    public struct DocumentType: Sendable, Equatable {
        public var role: String?
        public var contentTypes: [String]

        public init(role: String?, contentTypes: [String]) {
            self.role = role
            self.contentTypes = contentTypes
        }
    }

    static let terminalTypes: [UTType] = [.shellScript, .unixExecutable, UTType("com.apple.terminal.shell-script")].compactMap { $0 }

    public static let developerToolsCategory = "public.app-category.developer-tools"

    public static func kind(bundleIdentifier: String, category: String?, documentTypes: [DocumentType]) -> AppKind? {
        if bundleIdentifier.hasPrefix("com.apple.") { return nil }
        let isDeveloperTool = category == developerToolsCategory
        var isEditor = false
        for documentType in documentTypes {
            let types = documentType.contentTypes.compactMap { UTType($0) }
            let opensFolders = types.contains { $0 == .folder || $0 == .directory }
            switch documentType.role {
            case "Shell":
                return .terminal
            case "Editor":
                if types.contains(where: { type in terminalTypes.contains { type.conforms(to: $0) } }) { return .terminal }
                if opensFolders || types.contains(where: { $0.conforms(to: .sourceCode) }) { isEditor = true }
                if isDeveloperTool, types.contains(where: { $0.conforms(to: .text) }) { isEditor = true }
            default:
                if isDeveloperTool, opensFolders { isEditor = true }
            }
        }
        return isEditor ? .editor : nil
    }

    /// The document types in an Info.plist dictionary (`CFBundleDocumentTypes`).
    public static func documentTypes(fromInfo info: [String: Any]) -> [DocumentType] {
        let entries = info["CFBundleDocumentTypes"] as? [[String: Any]] ?? []
        return entries.map { entry in
            DocumentType(role: entry["CFBundleTypeRole"] as? String, contentTypes: entry["LSItemContentTypes"] as? [String] ?? [])
        }
    }
}
