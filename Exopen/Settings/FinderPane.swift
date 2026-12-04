import ExopenCore
import SwiftUI

struct FinderPane: View {
    @Environment(AppModel.self) private var model
    @State private var selection: ActionID?

    var body: some View {
        @Bindable var model = model
        Form {
            Section {
                menuItemList
                // The defaults stay in the menu: they are changed in General, not removed here.
                ListEditButtons(
                    canRemove: selection.map { !model.isDefault($0) } ?? false,
                    removeHelp: selection.map(model.isDefault) == true
                        ? String(localized: "The default terminal and editor stay in the menu. Change them in General.")
                        : nil
                ) {
                    guard let selection, !model.isDefault(selection) else { return }
                    model.settings.menuItems.removeAll { $0 == selection }
                    self.selection = nil
                } add: {
                    addMenu
                }
            } header: {
                Text("Menu Items")
            } footer: {
                Text("Up to \(ExopenSettings.maxMenuItems) items. Also used by the Exopen toolbar button. Drag to reorder. A new default terminal or editor replaces the previous one here.")
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle(String(localized: "Show in context menu"), isOn: $model.settings.showsInContextMenu)
                // Only the context menu can be grouped, so this follows the switch above.
                Toggle(String(localized: "Group items in an Exopen submenu"), isOn: $model.settings.groupsInSubmenu)
                    .disabled(!model.settings.showsInContextMenu)
                    .padding(.leading, 16)
                Toggle(String(localized: "Show Copy Path"), isOn: $model.settings.showsCopyPath)
                Toggle(String(localized: "Show app icons"), isOn: $model.settings.showsMenuIcons)
            } footer: {
                Text("The toolbar button’s menu is always shown, and never grouped.")
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle(String(localized: "Show drop targets while dragging files"), isOn: $model.settings.showsDropPanel)
            } header: {
                Text("Drag and Drop")
            } footer: {
                Text("While you drag files, the menu items appear beside the Finder window you drag from, or in the bottom-right corner of the screen. Drop the files on one to open them there. Needs Exopen running.")
                    .foregroundStyle(.secondary)
            }

        }
        .formStyle(.grouped)
    }

    private var menuItemList: some View {
        @Bindable var model = model
        return List(selection: $selection) {
            ForEach(model.settings.menuItems, id: \.self) { action in
                HStack {
                    AppIcon(app: model.iconApp(for: action))
                    Text(model.title(for: action))
                    Spacer()
                    Text(model.subtitle(for: action)).foregroundStyle(.secondary)
                }
                .tag(action)
            }
            .onMove { model.settings.menuItems.move(fromOffsets: $0, toOffset: $1) }
        }
        .listStyle(.bordered(alternatesRowBackgrounds: true))
        // As tall as its rows, so it never needs to scroll: a list inside a form can't.
        .settingsListHeight(rows: model.settings.menuItems.count)
        .overlay(alignment: .bottomLeading) {
            if model.settings.menuItems.isEmpty {
                // Ends on the + button below the list.
                EmptyListArrow().offset(EmptyListArrow.offset)
            }
        }
    }

    private var addMenu: some View {
        let available = MenuModel.availableActions(catalog: model.catalog, isInstalled: model.isInstalled)
            .filter { !model.settings.menuItems.contains($0) }
        return Menu {
            ForEach(available, id: \.self) { action in
                Button {
                    model.settings.addMenuItem(action)
                } label: {
                    Text(model.title(for: action))
                }
            }
        } label: {
            Image(systemName: "plus")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .disabled(available.isEmpty || !model.settings.canAddMenuItem)
        .help(model.settings.canAddMenuItem ? "" : String(localized: "The menu takes up to \(ExopenSettings.maxMenuItems) items. Remove one to add another."))
    }
}
