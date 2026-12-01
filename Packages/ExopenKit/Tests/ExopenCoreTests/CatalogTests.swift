import Foundation
import Testing
@testable import ExopenCore

/// The contract every built-in entry must meet. A new terminal or editor that passes these works in every
/// menu, picker and launch path.
@Suite("Built-in catalog")
struct CatalogTests {
    @Test func idsAreUniqueLowercaseAndNotCustom() {
        let ids = BuiltInCatalog.all.map(\.id)
        #expect(Set(ids).count == ids.count)
        for id in ids {
            #expect(id == id.lowercased(), "\(id) must be lowercase")
            #expect(!id.isEmpty && !id.contains(" ") && !id.contains(":") && !id.contains(Catalog.editionSeparator), "\(id) must be a plain token")
            #expect(!id.hasPrefix(AppDescriptor.customIDPrefix))
        }
    }

    @Test func bundleIdentifiersBelongToOneEntry() {
        let identifiers = BuiltInCatalog.all.flatMap(\.bundleIdentifiers)
        #expect(Set(identifiers).count == identifiers.count, "an edition belongs in its app's bundleIdentifiers")
    }

    @Test func namesAreUnique() {
        let names = BuiltInCatalog.all.map(\.name)
        #expect(Set(names).count == names.count)
    }

    @Test(arguments: BuiltInCatalog.all)
    func entryIsWellFormed(_ app: AppDescriptor) throws {
        #expect(!app.name.isEmpty)
        #expect(!app.bundleIdentifiers.isEmpty, "\(app.id) needs a bundle identifier")
        #expect(app.bundleIdentifiers.allSatisfy { $0.contains(".") && !$0.contains(" ") })
        #expect(app.applicationPath == nil, "built-in apps are found by bundle identifier")

        if case .arguments(let template, _) = app.open {
            try ArgumentTemplate.validate(template, allowing: ArgumentTemplate.openPlaceholders)
            #expect(ArgumentTemplate.referencesTargets(template), "\(app.id) must pass the targets")
        }
        if case .url(let template) = app.open {
            try URLTemplate.validate(template)
            let values = TemplateValues(directory: "/Users/me/a b&c=d#e", paths: [])
            let url = try #require(try URLTemplate.expand(template, with: values), "\(app.id): template must make a URL")
            #expect(url.scheme != nil && template.contains("{dir}"), "\(app.id) must pass {dir}")
            let query = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
            #expect(query.contains { $0.value == "/Users/me/a b&c=d#e" }, "\(app.id): the path must survive as one query value")
        }
        if case .script = app.open {
            Issue.record("\(app.id): scripts only run commands; open with .documents or .arguments")
        }
    }

    @Test(arguments: BuiltInCatalog.all.filter { $0.runCommand != nil })
    func runCommandRecipeIsComplete(_ app: AppDescriptor) throws {
        #expect(app.kind == .terminal, "only terminals run commands")
        switch app.runCommand {
        case .arguments(let template, _):
            try ArgumentTemplate.validate(template, allowing: ArgumentTemplate.runCommandPlaceholders)
            #expect(template.contains { $0.contains("{command}") }, "\(app.id) must pass {command}")
            #expect(template.contains { $0.contains("{dir}") }, "\(app.id) must start in {dir}")
        case .script, nil:
            break
        case .documents, .url:
            Issue.record("\(app.id): .documents and .url can't run a command")
        }
    }

    @Test func everyScriptedAppIsUsedOnce() {
        let used = BuiltInCatalog.all.compactMap { app -> ScriptedApp? in
            if case .script(let scripted) = app.runCommand { return scripted }
            return nil
        }
        #expect(used.sorted { $0.rawValue < $1.rawValue } == ScriptedApp.allCases.sorted { $0.rawValue < $1.rawValue })
    }

    @Test func defaultsExist() {
        let settings = ExopenSettings()
        #expect(BuiltInCatalog.terminals.contains { $0.id == settings.defaultTerminalID })
        #expect(BuiltInCatalog.editors.contains { $0.id == settings.defaultEditorID })
    }

    @Test func kindsMatchTheirLists() {
        #expect(BuiltInCatalog.terminals.allSatisfy { $0.kind == .terminal })
        #expect(BuiltInCatalog.editors.allSatisfy { $0.kind == .editor })
    }

    @Test func customAppsCannotShadowBuiltIns() {
        let impostor = AppDescriptor(id: "terminal", name: "Impostor", kind: .terminal, bundleIdentifiers: ["x.y"])
        let catalog = Catalog(custom: [impostor])
        #expect(catalog.app(id: "terminal")?.name == "Terminal")
        #expect(catalog.apps.count == BuiltInCatalog.all.count)
    }
}

extension AppDescriptor: CustomTestStringConvertible {
    public var testDescription: String { id }
}
