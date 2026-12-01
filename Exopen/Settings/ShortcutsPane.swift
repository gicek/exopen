import KeyboardShortcuts
import SwiftUI

struct ShortcutsPane: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Form {
            Section {
                KeyboardShortcuts.Recorder(String(localized: "Open in default terminal"), name: .openInTerminal)
                KeyboardShortcuts.Recorder(String(localized: "Open in default editor"), name: .openInEditor)
                KeyboardShortcuts.Recorder(String(localized: "Copy path"), name: .copyPath)
            } footer: {
                Text("Shortcuts act on the selection in Finder, or on the folder of the front Finder window.")
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle(String(localized: "Only when Finder is active"), isOn: $model.settings.shortcutsOnlyInFinder)
            } footer: {
                Text("Other apps keep these keys for themselves.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
