import ExopenCore
import SwiftUI

struct AppsPane: View {
    @Environment(AppModel.self) private var model
    @State private var selectedCommand: String?
    @State private var selectedApp: String?
    @State private var editingCommand: CommandAction?
    @State private var editingApp: AppDescriptor?
    @State private var showsAllCommands = false
    @State private var showsAllApps = false

    var body: some View {
        Form {
            Section {
                List(selection: $selectedCommand) {
                    ForEach(SettingsList.visible(model.settings.commands, isExpanded: showsAllCommands)) { command in
                        HStack {
                            AppIcon(app: model.catalog.app(id: command.terminalID))
                            Text(command.name)
                            Spacer()
                            Text(command.command).font(.callout.monospaced()).foregroundStyle(.secondary).lineLimit(1)
                        }
                        .tag(command.id)
                        .contextMenu { Button(String(localized: "Edit")) { editingCommand = command } }
                    }
                }
                .listStyle(.bordered(alternatesRowBackgrounds: true))
                .settingsListHeight(rows: SettingsList.visible(model.settings.commands, isExpanded: showsAllCommands).count)
                .onDoubleClick(of: selectedCommand) { id in editingCommand = model.catalog.command(id: id) }
                ListEditButtons(
                    canRemove: selectedCommand != nil,
                    expansion: ListExpansion(count: model.settings.commands.count, isExpanded: $showsAllCommands)
                ) {
                    if let selectedCommand { model.removeCommand(id: selectedCommand) }
                    selectedCommand = nil
                } add: {
                    Button {
                        editingCommand = CommandAction(name: "", terminalID: model.commandTerminals.first?.id ?? "terminal", command: "")
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            } header: {
                Text("Commands")
            } footer: {
                Text("Run a command in a terminal at the selected folder, for terminal editors and tools such as Neovim, Helix or lazygit.")
                    .foregroundStyle(.secondary)
            }

            Section {
                List(selection: $selectedApp) {
                    ForEach(SettingsList.visible(model.settings.customApps, isExpanded: showsAllApps)) { app in
                        HStack {
                            AppIcon(app: app)
                            Text(app.name)
                            Spacer()
                            Text(app.kind.label).foregroundStyle(.secondary)
                        }
                        .tag(app.id)
                        .contextMenu { Button(String(localized: "Edit")) { editingApp = app } }
                    }
                }
                .listStyle(.bordered(alternatesRowBackgrounds: true))
                .settingsListHeight(rows: SettingsList.visible(model.settings.customApps, isExpanded: showsAllApps).count)
                .onDoubleClick(of: selectedApp) { id in editingApp = model.catalog.app(id: id) }
                ListEditButtons(
                    canRemove: selectedApp != nil,
                    expansion: ListExpansion(count: model.settings.customApps.count, isExpanded: $showsAllApps)
                ) {
                    if let selectedApp { model.removeCustomApp(id: selectedApp) }
                    selectedApp = nil
                } add: {
                    Button {
                        editingApp = AppDescriptor(
                            id: AppDescriptor.customIDPrefix + UUID().uuidString, name: "", kind: .editor, bundleIdentifiers: []
                        )
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            } header: {
                Text("Custom Apps")
            } footer: {
                Text("Add any app that isn’t built in. Double-click an item to edit it.")
                    .foregroundStyle(.secondary)
            }

            if !model.discovered.isEmpty {
                Section {
                    ForEach(model.discovered) { discovered in
                        HStack {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: discovered.path))
                                .resizable()
                                .frame(width: 16, height: 16)
                            Text(discovered.name)
                            Text(discovered.kind.label).foregroundStyle(.secondary)
                            Spacer()
                            Button(String(localized: "Add")) { editingApp = discovered.descriptor() }
                        }
                    }
                } header: {
                    Text("Discovered")
                } footer: {
                    Text("Installed apps that look like terminals or editors but aren’t built in. Check the kind before adding one.")
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                BuiltInList(kind: .terminal)
                BuiltInList(kind: .editor)
            } header: {
                Text("Built In")
            }
        }
        .formStyle(.grouped)
        .task { await model.refreshDiscoveredApps() }
        // A new item goes at the end, which a collapsed list hides; a hidden selection can't be removed.
        .onChange(of: model.settings.commands.count) { old, new in if new > old { showsAllCommands = true } }
        .onChange(of: model.settings.customApps.count) { old, new in if new > old { showsAllApps = true } }
        .onChange(of: showsAllCommands) { selectedCommand = nil }
        .onChange(of: showsAllApps) { selectedApp = nil }
        .sheet(item: $editingCommand) { command in
            CommandEditor(command: command, isNew: model.catalog.command(id: command.id) == nil)
        }
        .sheet(item: $editingApp) { app in
            CustomAppEditor(app: app, isNew: model.catalog.app(id: app.id) == nil)
        }
    }
}

private struct BuiltInList: View {
    @Environment(AppModel.self) private var model
    let kind: AppKind

    var body: some View {
        let apps = BuiltInCatalog.all.filter { $0.kind == kind }
        let installedCount = apps.filter(model.isInstalled).count
        DisclosureGroup {
            ForEach(apps) { app in
                HStack {
                    AppIcon(app: app)
                    Text(app.name)
                    Spacer()
                    if !model.isInstalled(app) {
                        Text("Not installed").foregroundStyle(.tertiary)
                    } else if app.canRunCommands {
                        Text("Runs commands").foregroundStyle(.secondary)
                    }
                }
            }
        } label: {
            LabeledContent(kind == .terminal ? String(localized: "Terminals") : String(localized: "Editors")) {
                Text("\(installedCount) of \(apps.count) installed")
            }
        }
    }
}

private extension View {
    /// Runs `action` with the selected row on a double click anywhere in the list.
    func onDoubleClick(of selection: String?, perform action: @escaping (String) -> Void) -> some View {
        simultaneousGesture(TapGesture(count: 2).onEnded {
            if let selection { action(selection) }
        })
    }
}
