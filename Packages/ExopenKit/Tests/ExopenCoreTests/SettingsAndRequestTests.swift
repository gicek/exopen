import Foundation
import Testing
@testable import ExopenCore

@Suite("Actions, settings and menus")
struct SettingsTests {
    @Test(arguments: [
        ActionID.defaultTerminal, .defaultEditor, .copyPath, .app("zed"), .command("6F1C-42"), .app("custom.A:B"),
    ])
    func actionRawValuesRoundTrip(_ action: ActionID) {
        #expect(ActionID(rawValue: action.rawValue) == action)
    }

    @Test(arguments: ["", "app:", "command:", "open", "App:zed"])
    func invalidActionsAreRejected(_ raw: String) {
        #expect(ActionID(rawValue: raw) == nil)
    }

    @Test func settingsRoundTrip() throws {
        var settings = ExopenSettings()
        settings.menuItems = [.app("zed"), .command("c1"), .app("terminal")]
        settings.commands = [CommandAction(id: "c1", name: "Neovim", terminalID: "kitty", command: "nvim {paths}")]
        settings.customApps = [AppDescriptor(
            id: "custom.x", name: "X", kind: .editor, bundleIdentifiers: ["com.x"],
            open: .arguments(template: ["{paths}"], newInstance: true)
        )]
        let data = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(ExopenSettings.self, from: data) == settings)
    }

    @Test func missingKeysTakeDefaultsAndUnknownItemsAreDropped() throws {
        let json = #"{"defaultEditorID":"zed","menuItems":["app:zed","something-new","app:ghostty"],"futureKey":1}"#
        let settings = try JSONDecoder().decode(ExopenSettings.self, from: Data(json.utf8))
        #expect(settings.defaultEditorID == "zed")
        #expect(settings.defaultTerminalID == "terminal")
        #expect(settings.menuItems == [.app("zed"), .app("ghostty")])
        #expect(settings.showsCopyPath)
    }

    @Test func emptyObjectIsTheDefaults() throws {
        #expect(try JSONDecoder().decode(ExopenSettings.self, from: Data("{}".utf8)) == ExopenSettings())
    }

    @Test func initialSettingsPickTheFirstInstalledEditor() {
        let settings = ExopenSettings.initial { ["cursor", "zed"].contains($0.id) }
        #expect(settings.defaultEditorID == "cursor")
        #expect(settings.menuItems == [.app("terminal"), .app("cursor")])
        #expect(ExopenSettings.initial { _ in false }.defaultEditorID == "textedit")
    }

    /// First run: the guide starts with Terminal and the first installed editor in the menu; the terminal
    /// and editor chosen in the guide take their places.
    @Test func theGuidesChoicesEndUpInTheMenu() {
        var settings = ExopenSettings.initial { ["zed", "cursor", "ghostty"].contains($0.id) }
        #expect(settings.menuItems == [.app("terminal"), .app("cursor")])
        let before = settings
        settings.defaultTerminalID = "ghostty"
        settings.defaultEditorID = "zed"
        settings.includeNewDefaults(comparedTo: before)
        #expect(settings.menuItems == [.app("ghostty"), .app("zed")])
    }

    @Test func choosingADefaultKeepsTheListAndAddsWhatIsMissing() {
        let before = ExopenSettings(defaultTerminalID: "terminal", menuItems: [.app("terminal"), .app("zed"), .app("kaku")])
        var listed = before
        listed.defaultTerminalID = "kaku"
        listed.includeNewDefaults(comparedTo: before)
        #expect(listed.menuItems == [.app("terminal"), .app("zed"), .app("kaku")], "already listed: nothing moves")

        var swapped = before
        swapped.defaultTerminalID = "ghostty"
        swapped.includeNewDefaults(comparedTo: before)
        #expect(swapped.menuItems == [.app("ghostty"), .app("zed"), .app("kaku")], "takes the old default's place")

        var appended = before
        appended.menuItems = [.app("zed")]
        var after = appended
        after.defaultTerminalID = "ghostty"
        after.includeNewDefaults(comparedTo: appended)
        #expect(after.menuItems == [.app("zed"), .app("ghostty")], "the old default wasn't listed: added at the end")

        var unchanged = before
        unchanged.menuItems = []
        unchanged.includeNewDefaults(comparedTo: before)
        #expect(unchanged.menuItems.isEmpty, "removing items isn't undone when the defaults stay")
    }

    @Test func theMenuTakesEightItems() {
        var settings = ExopenSettings(menuItems: [])
        for index in 0..<ExopenSettings.maxMenuItems {
            let added = settings.addMenuItem(.app("app\(index)"))
            #expect(added)
        }
        #expect(settings.menuItems.count == 8)
        #expect(!settings.canAddMenuItem)
        let oneMore = settings.addMenuItem(.app("one-more"))
        #expect(!oneMore)
        #expect(settings.menuItems.count == 8)

        settings.menuItems.removeLast()
        let listed = settings.addMenuItem(.app("app0"))
        #expect(!listed, "already listed")
        let command = settings.addMenuItem(.command("c1"))
        #expect(command)
    }

    @Test func aFullMenuSwapsDefaultsButTakesNoNewOne() {
        let full = (0..<ExopenSettings.maxMenuItems).map { ActionID.app("app\($0)") }
        let before = ExopenSettings(defaultTerminalID: "app0", menuItems: full)
        var swapped = before
        swapped.defaultTerminalID = "ghostty"
        swapped.includeNewDefaults(comparedTo: before)
        #expect(swapped.menuItems == [.app("ghostty")] + full.dropFirst(), "takes the old default's place")

        let unlisted = ExopenSettings(defaultTerminalID: "terminal", menuItems: full)
        var after = unlisted
        after.defaultTerminalID = "ghostty"
        after.includeNewDefaults(comparedTo: unlisted)
        #expect(after.menuItems == full, "no room at the end")
    }

    @Test func aLongerSavedMenuIsKept() throws {
        let items = (0..<10).map { "\"app:app\($0)\"" }.joined(separator: ",")
        let settings = try JSONDecoder().decode(ExopenSettings.self, from: Data("{\"menuItems\":[\(items)]}".utf8))
        #expect(settings.menuItems.count == 10)
        #expect(!settings.canAddMenuItem)
    }

    @Test func resolvingFollowsTheDefaults() throws {
        var settings = ExopenSettings()
        settings.defaultTerminalID = "ghostty"
        settings.commands = [CommandAction(id: "c", name: "Helix", terminalID: "wezterm", command: "hx")]
        let catalog = Catalog(settings: settings)
        #expect(try catalog.resolve(.defaultTerminal, settings: settings) == .open(catalog.app(id: "ghostty")!))
        #expect(try catalog.resolve(.command("c"), settings: settings) == .run(settings.commands[0], in: catalog.app(id: "wezterm")!))
        #expect(throws: ActionError.unknownApp("nope")) { try catalog.resolve(.app("nope"), settings: settings) }
        settings.defaultEditorID = nil
        #expect(throws: ActionError.noDefault(.editor)) { try catalog.resolve(.defaultEditor, settings: settings) }
    }

    @Test func menuSkipsUninstalledAppsAndDuplicates() {
        var settings = ExopenSettings()
        settings.defaultTerminalID = "ghostty"
        settings.commands = [
            CommandAction(id: "a", name: "Neovim", terminalID: "kitty", command: "nvim"),
            CommandAction(id: "b", name: "Helix", terminalID: "wezterm", command: "hx"),
        ]
        settings.menuItems = [.defaultTerminal, .app("ghostty"), .app("zed"), .app("nope"), .command("a"), .command("b"), .copyPath]
        let installed: Set<String> = ["ghostty", "kitty"]
        let entries = MenuModel.entries(settings: settings, catalog: Catalog(settings: settings)) { installed.contains($0.id) }
        #expect(entries.map(\.action) == [.defaultTerminal, .command("a"), .copyPath])
        #expect(entries.map(\.title) == [.openIn("Ghostty"), .command("Neovim"), .copyPath])
    }

    @Test func copyPathCanBeHidden() {
        var settings = ExopenSettings()
        settings.showsCopyPath = false
        let entries = MenuModel.entries(settings: settings, catalog: Catalog()) { _ in true }
        #expect(!entries.contains { $0.action == .copyPath })
    }

    @Test func clipboardText() {
        let urls = [URL(filePath: "/a b/c"), URL(filePath: "/d")]
        #expect(PathFormatter.clipboardString(for: urls, escaped: false) == "/a b/c\n/d")
        #expect(PathFormatter.clipboardString(for: urls, escaped: true) == "/a\\ b/c\n/d")
    }

    @Test func appGroupNeedsATeamPrefix() {
        #expect(AppGroup.isUsable("ABCDE12345.com.gicek.exopen"))
        #expect(!AppGroup.isUsable(".com.gicek.exopen"))
        #expect(!AppGroup.isUsable("com.gicek.exopen"))
        #expect(!AppGroup.isUsable("$(TeamIdentifierPrefix)com.gicek.exopen"))
    }

    @Test func storeRoundTripAndToken() throws {
        let defaults = try #require(UserDefaults(suiteName: "ExopenTests-\(UUID().uuidString)"))
        let store = SettingsStore(defaults: defaults)
        #expect(store.load() == nil)
        #expect(store.requestToken == nil)
        var settings = ExopenSettings()
        settings.groupsInSubmenu = true
        store.save(settings)
        #expect(store.load() == settings)
        let token = store.ensureRequestToken()
        #expect(token.count == 64)
        #expect(store.ensureRequestToken() == token)
    }
}

@Suite("exopen:// requests")
struct RequestTests {
    @Test func roundTripsAwkwardPaths() throws {
        let paths = ["/Users/me/a b", "/tmp/50%+done&x=y#z", "/tmp/日本語/it's", "/tmp/?q"]
        let request = ExopenRequest(action: .app("zed"), paths: paths, token: "t")
        let decoded = try #require(ExopenRequest(url: request.url))
        #expect(decoded == request)
    }

    @Test func pathlessRequestsNeedNoToken() throws {
        let request = try #require(ExopenRequest(url: URL(string: "exopen://open?action=terminal")!))
        #expect(request.authorization(expectedToken: RequestToken.generate()) == .allowed)
    }

    @Test func requestsWithPathsNeedTheToken() throws {
        let token = RequestToken.generate()
        let good = ExopenRequest(action: .defaultEditor, paths: ["/etc"], token: token)
        #expect(good.authorization(expectedToken: token) == .allowed)
        #expect(ExopenRequest(action: .defaultEditor, paths: ["/etc"]).authorization(expectedToken: token) == .invalidToken)
        #expect(ExopenRequest(action: .defaultEditor, paths: ["/etc"], token: "x").authorization(expectedToken: token) == .invalidToken)
    }

    @Test(arguments: [
        "https://open?action=terminal",
        "exopen://run?action=terminal",
        "exopen://open",
        "exopen://open?action=bogus",
        "exopen://open?action=terminal&action=editor",
        "exopen://open?action=terminal&path=relative/path",
        "exopen://open?action=terminal&path=/a%00b",
        "exopen://open?action=terminal&token=a&token=b",
    ])
    func malformedRequestsAreRejected(_ string: String) {
        #expect(ExopenRequest(url: URL(string: string)!) == nil)
    }

    @Test func tooManyPathsAreRejected() {
        let request = ExopenRequest(action: .defaultEditor, paths: Array(repeating: "/a", count: ExopenRequest.maximumPathCount + 1))
        #expect(ExopenRequest(url: request.url) == nil)
    }

    @Test func tokensAreRandomAndComparedExactly() {
        let a = RequestToken.generate(), b = RequestToken.generate()
        #expect(a != b)
        #expect(RequestToken.matches(a, a))
        #expect(!RequestToken.matches(a, b))
        #expect(!RequestToken.matches("", ""))
        #expect(!RequestToken.matches(String(a.dropLast()), a))
    }
}
