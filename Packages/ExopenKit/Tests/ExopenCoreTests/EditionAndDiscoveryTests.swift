import Foundation
import Testing
@testable import ExopenCore

@Suite("Editions")
struct EditionTests {
    let zed = BuiltInCatalog.all.first { $0.id == "zed" }!

    @Test func oneInstalledEditionIsOneEntry() {
        let catalog = Catalog(editions: InstalledEditions(names: ["dev.zed.Zed-Preview": "Zed Preview"]))
        #expect(catalog.apps.filter { $0.id.hasPrefix("zed") }.map(\.id) == ["zed"])
    }

    @Test func severalInstalledEditionsAreListedSeparately() throws {
        let catalog = Catalog(editions: InstalledEditions(names: ["dev.zed.Zed": "Zed", "dev.zed.Zed-Preview": "Zed Preview"]))
        let entries = catalog.apps.filter { $0.id.hasPrefix("zed") }
        #expect(entries.map(\.id) == ["zed", "zed@dev.zed.Zed-Preview"])
        let preview = try #require(entries.last)
        #expect(preview.name == "Zed Preview")
        #expect(preview.bundleIdentifiers == ["dev.zed.Zed-Preview"])
        // The preferred edition keeps the app's id, so settings that name it don't change.
        #expect(entries.first == zed)
    }

    @Test func editionsWithTheSameNameAreToldApart() {
        let catalog = Catalog(editions: InstalledEditions(names: ["com.sublimetext.4": "Sublime Text", "com.sublimetext.3": "Sublime Text"]))
        #expect(catalog.app(id: "sublime-text@com.sublimetext.3")?.name == "Sublime Text (com.sublimetext.3)")
    }

    @Test func editionIDsResolveWithoutEditionInformation() {
        let catalog = Catalog()
        #expect(catalog.app(id: "zed@dev.zed.Zed-Preview")?.bundleIdentifiers == ["dev.zed.Zed-Preview"])
        #expect(catalog.app(id: "zed@com.example.other") == nil, "only the app's own editions")
        #expect(catalog.app(id: "zed@dev.zed.Zed") == nil, "the preferred edition is the app itself")
        #expect(catalog.app(id: "nope@dev.zed.Zed-Preview") == nil)
    }

    @Test func editionActionsResolveAndPlan() throws {
        let settings = ExopenSettings(defaultEditorID: "zed@dev.zed.Zed-Preview")
        let resolved = try Catalog(settings: settings).resolve(.defaultEditor, settings: settings)
        guard case .open(let app) = resolved else {
            Issue.record("expected an app, got \(resolved)")
            return
        }
        #expect(app.bundleIdentifiers == ["dev.zed.Zed-Preview"])
        #expect(ActionID(rawValue: ActionID.app(app.id).rawValue) == .app("zed@dev.zed.Zed-Preview"))
    }

    @Test func containsKnowsEveryEdition() {
        #expect(Catalog().contains(bundleIdentifier: "dev.zed.Zed-Preview"))
        #expect(!Catalog().contains(bundleIdentifier: "com.example.unknown"))
    }
}

@Suite("Discovery")
struct DiscoveryTests {
    typealias DocumentType = AppClassifier.DocumentType

    func kind(_ types: [DocumentType], category: String? = nil, id: String = "com.example.app") -> AppKind? {
        AppClassifier.kind(bundleIdentifier: id, category: category, documentTypes: types)
    }

    @Test func shellRoleMeansTerminal() {
        #expect(kind([DocumentType(role: "Shell", contentTypes: ["public.item"])]) == .terminal)
        #expect(kind([DocumentType(role: "Editor", contentTypes: ["public.shell-script"])]) == .terminal)
    }

    @Test func editingCodeOrFoldersMeansEditor() {
        #expect(kind([DocumentType(role: "Editor", contentTypes: ["public.swift-source"])]) == .editor)
        #expect(kind([DocumentType(role: "Editor", contentTypes: ["public.folder", "public.plain-text"])]) == .editor)
    }

    @Test func developerToolsThatOpenFoldersAreEditors() {
        let folderViewer = [DocumentType(role: "Viewer", contentTypes: ["public.folder"])]
        #expect(kind(folderViewer, category: AppClassifier.developerToolsCategory) == .editor)
        #expect(kind(folderViewer, category: "public.app-category.utilities") == nil)
    }

    @Test func viewersAndPlainTextAppsAreLeftOut() {
        #expect(kind([DocumentType(role: "Viewer", contentTypes: ["public.swift-source", "public.html"])]) == nil)
        #expect(kind([DocumentType(role: "Editor", contentTypes: ["public.plain-text", "net.daringfireball.markdown"])], category: "public.app-category.productivity") == nil)
        #expect(kind([]) == nil)
    }

    @Test func appleAppsAreLeftOut() {
        #expect(kind([DocumentType(role: "Shell", contentTypes: [])], id: "com.apple.Terminal") == nil)
    }

    @Test func readsInfoPlistDocumentTypes() {
        let info: [String: Any] = ["CFBundleDocumentTypes": [
            ["CFBundleTypeRole": "Editor", "LSItemContentTypes": ["public.folder"]],
            ["CFBundleTypeRole": "Viewer"],
        ]]
        #expect(AppClassifier.documentTypes(fromInfo: info) == [
            DocumentType(role: "Editor", contentTypes: ["public.folder"]),
            DocumentType(role: "Viewer", contentTypes: []),
        ])
    }

    @Test func discoveredAppsBecomeCustomApps() {
        let app = DiscoveredApp(bundleIdentifier: "com.example.ide", name: "IDE", path: "/Applications/IDE.app", kind: .editor)
        let descriptor = app.descriptor()
        #expect(descriptor.isCustom)
        #expect(descriptor.bundleIdentifiers == ["com.example.ide"])
        #expect(descriptor.open == .documents)
    }
}
