import Foundation
import Testing
@testable import ExopenCore

struct FakeLocator: AppLocating {
    var missing: Set<String> = []

    func applicationURL(for app: AppDescriptor) -> URL? {
        missing.contains(app.id) ? nil : URL(filePath: "/Applications/\(app.name).app")
    }
}

struct FakeInspector: FileInspecting {
    var kinds: [String: ItemKind]

    func kind(of url: URL) -> ItemKind {
        kinds[url.path] ?? .missing
    }
}

@Suite("Targets and launch plans")
struct LaunchPlannerTests {
    let planner = LaunchPlanner(locator: FakeLocator(), shell: "/bin/zsh")
    let desktop = URL(filePath: "/Users/me/Desktop")
    let inspector = FakeInspector(kinds: [
        "/p": .directory,
        "/p/file.txt": .file,
        "/p/Some.app": .file,
        "/p/sub": .directory,
    ])

    func targets(_ paths: String...) -> Targets {
        Targets(selection: paths.map { URL(filePath: $0) }, fallback: desktop, inspector: inspector)
    }

    func app(_ id: String) -> AppDescriptor {
        BuiltInCatalog.all.first { $0.id == id }!
    }

    @Test func folderSelectionTargetsTheFolder() {
        let targets = targets("/p/sub")
        #expect(targets.directory.path == "/p/sub")
        #expect(targets.items.map(\.path) == ["/p/sub"])
    }

    @Test func fileSelectionTargetsItsFolder() {
        let targets = targets("/p/file.txt", "/p/sub")
        #expect(targets.directory.path == "/p")
        #expect(targets.items.map(\.path) == ["/p/file.txt", "/p/sub"])
    }

    @Test func packagesCountAsFiles() {
        #expect(targets("/p/Some.app").directory.path == "/p")
    }

    @Test func missingItemsFallBackToTheDesktop() {
        let targets = targets("/gone")
        #expect(targets.directory == desktop)
        #expect(targets.items == [desktop])
        #expect(self.targets().directory == desktop)
    }

    @Test func terminalsGetTheDirectoryAndEditorsTheItems() throws {
        let selection = targets("/p/file.txt", "/p/sub")
        #expect(try planner.plan(opening: app("ghostty"), targets: selection)
            == .openDocuments(application: URL(filePath: "/Applications/Ghostty.app"), documents: [selection.directory]))
        #expect(selection.directory.path == "/p")
        #expect(try planner.plan(opening: app("zed"), targets: selection)
            == .openDocuments(application: URL(filePath: "/Applications/Zed.app"), documents: selection.items))
    }

    @Test func argumentRecipesExpandTheTemplate() throws {
        let plan = try planner.plan(opening: app("wezterm"), targets: targets("/p/sub"))
        #expect(plan == .launch(application: URL(filePath: "/Applications/WezTerm.app"), arguments: ["start", "--cwd", "/p/sub"], newInstance: true))
    }

    @Test func scriptedTerminalsCdBeforeTheCommand() throws {
        let command = CommandAction(name: "Neovim", terminalID: "terminal", command: "nvim {paths}")
        let plan = try planner.plan(running: command, in: app("terminal"), targets: targets("/p/file.txt"))
        #expect(plan == .script(.terminal, application: URL(filePath: "/Applications/Terminal.app"), commandLine: "cd /p && nvim /p/file.txt"))
    }

    @Test func argumentTerminalsRunTheCommandThroughTheLoginShell() throws {
        let command = CommandAction(name: "lazygit", terminalID: "kitty", command: "lazygit")
        let plan = try planner.plan(running: command, in: app("kitty"), targets: targets("/p/sub"))
        guard case .launch(_, let arguments, true) = plan else {
            Issue.record("expected a new-instance launch, got \(plan)")
            return
        }
        #expect(arguments.suffix(7) == ["--directory", "/p/sub", "/bin/zsh", "-l", "-i", "-c", "lazygit"])
    }

    @Test func terminalsWithoutCommandSupportAreRejected() {
        let command = CommandAction(name: "x", terminalID: "ghostty", command: "x")
        #expect(throws: ActionError.commandsNotSupported(terminalName: "Ghostty")) {
            try planner.plan(running: command, in: app("ghostty"), targets: targets("/p"))
        }
    }

    @Test func missingAppsAreReported() {
        let planner = LaunchPlanner(locator: FakeLocator(missing: ["zed"]), shell: "/bin/zsh")
        #expect(throws: ActionError.notInstalled(appName: "Zed")) {
            try planner.plan(opening: app("zed"), targets: targets("/p"))
        }
    }

    @Test func customArgumentAppsWork() throws {
        let custom = AppDescriptor(
            id: "custom.1", name: "Tool", kind: .editor, bundleIdentifiers: [], applicationPath: "/Applications/Tool.app",
            open: .arguments(template: ["--open", "{paths}"], newInstance: false)
        )
        let plan = try planner.plan(opening: custom, targets: targets("/p/file.txt", "/p/sub"))
        #expect(plan == .launch(application: URL(filePath: "/Applications/Tool.app"), arguments: ["--open", "/p/file.txt", "/p/sub"], newInstance: false))
    }

    @Test func urlRecipesOpenAnEncodedURL() throws {
        let plan = try planner.plan(opening: app("claude"), targets: targets("/p/file.txt"))
        #expect(plan == .openURL(URL(string: "claude://code/new?folder=/p")!, application: URL(filePath: "/Applications/Claude.app")))
    }

    @Test func urlTemplatesEncodeEverythingThatCouldChangeTheURL() throws {
        let values = TemplateValues(directory: "/a b/?x=1&y#z%", paths: [])
        let url = try URLTemplate.expand("app://open?dir={dir}&mode=1", with: values)
        #expect(url?.absoluteString == "app://open?dir=/a%20b/%3Fx%3D1%26y%23z%25&mode=1")
        #expect(throws: TemplateError.placeholderNotAllowed(.paths)) { try URLTemplate.validate("app://x?{paths}") }
        #expect(try URLTemplate.expand("not a url {dir}", with: values) == nil)
    }
}
