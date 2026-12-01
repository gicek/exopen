import ExopenCore
import ExopenPlatform
import SwiftUI
import UniformTypeIdentifiers

/// Adds or edits a ``CommandAction``.
struct CommandEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var command: CommandAction
    let isNew: Bool

    private var validationError: String? {
        do {
            try CommandTemplate.validate(command.command)
        } catch {
            return error.message
        }
        return nil
    }

    private var canSave: Bool {
        !command.name.trimmed.isEmpty && !command.command.trimmed.isEmpty && validationError == nil
            && model.catalog.app(id: command.terminalID)?.canRunCommands == true
    }

    var body: some View {
        EditorSheet(title: isNew ? String(localized: "New Command") : String(localized: "Edit Command"), canSave: canSave) {
            Form {
                TextField(String(localized: "Name"), text: $command.name, prompt: Text("Neovim"))
                Picker(String(localized: "Terminal"), selection: $command.terminalID) {
                    ForEach(terminals) { AppLabel(app: $0).tag($0.id) }
                }
                VStack(alignment: .leading, spacing: 6) {
                    TextField(String(localized: "Command"), text: $command.command, prompt: Text(verbatim: "nvim {paths}"))
                        .font(.body.monospaced())
                        .autocorrectionDisabled()
                    if let validationError {
                        Text(validationError).foregroundStyle(.red).font(.callout)
                    }
                }
                Text("Runs in your login shell, in the selected folder. {paths} inserts the selected items, {path} the first one and {dir} the folder, each quoted for the shell.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        } save: {
            command.name = command.name.trimmed
            model.saveCommand(command)
            dismiss()
        }
    }

    private var terminals: [AppDescriptor] {
        var terminals = model.commandTerminals
        if let current = model.catalog.app(id: command.terminalID), !terminals.contains(current) { terminals.append(current) }
        return terminals
    }
}

/// Adds or edits a custom app.
struct CustomAppEditor: View {
    enum Method: Hashable {
        case documents, arguments, url
    }

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var app: AppDescriptor
    @State private var method: Method
    @State private var argumentsText: String
    @State private var newInstance: Bool
    @State private var urlText: String
    let isNew: Bool

    init(app: AppDescriptor, isNew: Bool) {
        _app = State(initialValue: app)
        self.isNew = isNew
        _argumentsText = State(initialValue: "{paths}")
        _newInstance = State(initialValue: true)
        _urlText = State(initialValue: "")
        switch app.open {
        case .arguments(let template, let newInstance):
            _method = State(initialValue: .arguments)
            _argumentsText = State(initialValue: ArgumentSplitter.join(template))
            _newInstance = State(initialValue: newInstance)
        case .url(let template):
            _method = State(initialValue: .url)
            _urlText = State(initialValue: template)
        case .documents, .script:
            _method = State(initialValue: .documents)
        }
    }

    /// The recipe the form describes, or the reason it doesn't describe a valid one.
    private var recipe: Result<LaunchRecipe, RecipeError> {
        switch method {
        case .documents: return .success(.documents)
        case .url: return urlRecipe
        case .arguments: break
        }
        do {
            let template = try ArgumentSplitter.split(argumentsText)
            try ArgumentTemplate.validate(template, allowing: ArgumentTemplate.openPlaceholders)
            guard ArgumentTemplate.referencesTargets(template) else {
                return .failure(RecipeError(message: String(localized: "Include {dir}, {path} or {paths}, or the app won’t know what to open.")))
            }
            return .success(.arguments(template: template, newInstance: newInstance))
        } catch let error as TemplateError {
            return .failure(RecipeError(message: error.message))
        } catch {
            return .failure(RecipeError(message: String(localized: "A quote is not closed.")))
        }
    }

    private var urlRecipe: Result<LaunchRecipe, RecipeError> {
        let template = urlText.trimmed
        do {
            try URLTemplate.validate(template)
        } catch {
            return .failure(RecipeError(message: error.message))
        }
        guard template.contains("{dir}") || template.contains("{path}") else {
            return .failure(RecipeError(message: String(localized: "Include {dir} or {path}, or the app won’t know what to open.")))
        }
        let sample = TemplateValues(directory: "/tmp", paths: ["/tmp"])
        guard (try? URLTemplate.expand(template, with: sample)) != nil else {
            return .failure(RecipeError(message: String(localized: "The URL template doesn’t make a valid URL.")))
        }
        return .success(.url(template: template))
    }

    struct RecipeError: Error {
        let message: String
    }

    private var hasApplication: Bool { !app.bundleIdentifiers.isEmpty || app.applicationPath != nil }

    var body: some View {
        EditorSheet(
            title: isNew ? String(localized: "New App") : String(localized: "Edit App"),
            canSave: hasApplication && !app.name.trimmed.isEmpty && (try? recipe.get()) != nil
        ) {
            Form {
                LabeledContent(String(localized: "Application")) {
                    HStack {
                        if hasApplication {
                            AppIcon(app: app)
                            Text(app.bundleIdentifiers.first ?? app.applicationPath ?? "")
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Button(String(localized: "Choose"), action: chooseApplication)
                    }
                }
                TextField(String(localized: "Name"), text: $app.name)
                Picker(String(localized: "Kind"), selection: $app.kind) {
                    ForEach(AppKind.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                Text(app.kind == .terminal
                     ? String(localized: "Receives the selected folder, or the folder of the selected file.")
                     : String(localized: "Receives every selected item."))
                    .font(.callout)
                    .foregroundStyle(.secondary)

                Picker(String(localized: "Open with"), selection: $method) {
                    Text("Documents (like open -a)").tag(Method.documents)
                    Text("Command-line arguments").tag(Method.arguments)
                    Text("URL scheme").tag(Method.url)
                }
                .pickerStyle(.radioGroup)

                if method == .url {
                    VStack(alignment: .leading, spacing: 6) {
                        TextField(String(localized: "URL"), text: $urlText, prompt: Text(verbatim: "myapp://open?path={dir}"))
                            .font(.body.monospaced())
                            .autocorrectionDisabled()
                        if case .failure(let error) = recipe {
                            Text(error.message).foregroundStyle(.red).font(.callout)
                        }
                        Text("Opened with this app. {dir} is the folder and {path} the first item, both percent-encoded.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }

                if method == .arguments {
                    VStack(alignment: .leading, spacing: 6) {
                        TextField(String(localized: "Arguments"), text: $argumentsText, prompt: Text(verbatim: "--working-directory {dir}"))
                            .font(.body.monospaced())
                            .autocorrectionDisabled()
                        if case .failure(let error) = recipe {
                            Text(error.message).foregroundStyle(.red).font(.callout)
                        }
                        Text("Split like a shell command line. {dir} is the folder, {path} the first item, {paths} every item (as separate arguments).")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Toggle(String(localized: "Start a new instance each time"), isOn: $newInstance)
                    Text("Most apps only read arguments when they start, so leave this on unless the app forwards them to its running instance.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
        } save: {
            guard case .success(let recipe) = recipe else { return }
            app.name = app.name.trimmed
            app.open = recipe
            if isNew { model.addCustomApp(app) } else { model.replaceCustomApp(app) }
            dismiss()
        }
        .onAppear { if isNew && !hasApplication { chooseApplication() } }
    }

    private func chooseApplication() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(filePath: "/Applications")
        panel.prompt = String(localized: "Choose")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let bundle = Bundle(url: url)
        app.bundleIdentifiers = bundle?.bundleIdentifier.map { [$0] } ?? []
        app.applicationPath = url.path
        if app.name.trimmed.isEmpty {
            app.name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        }
        model.refreshInstalledApps()
    }
}

/// The frame shared by the editor sheets: a title, the form, and Cancel and Save buttons.
private struct EditorSheet<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let canSave: Bool
    @ViewBuilder let content: () -> Content
    let save: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Text(title).font(.headline).padding(.top, 16)
            content().formStyle(.grouped)
            HStack {
                Spacer()
                Button(String(localized: "Cancel"), role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(String(localized: "Save"), action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave)
            }
            .padding([.horizontal, .bottom], 20)
        }
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
