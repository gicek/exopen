import ExopenCore
import ExopenPlatform
import ServiceManagement
import SwiftUI

struct GeneralPane: View {
    @Environment(AppModel.self) private var model
    @Environment(UpdateController.self) private var updates
    @State private var loginItemStatus = LoginItem.status
    @State private var loginItemError: String?

    var body: some View {
        @Bindable var model = model
        @Bindable var updates = updates
        Form {
            SetupSection()

            Section {
                Toggle(String(localized: "Launch at login"), isOn: loginItemBinding)
                if loginItemStatus == .requiresApproval {
                    LabeledContent(String(localized: "Waiting for your approval in System Settings.")) {
                        Button(String(localized: "Open Login Items")) { LoginItem.openSystemSettings() }
                    }
                    .foregroundStyle(.secondary)
                }
                if let loginItemError {
                    Text(loginItemError).foregroundStyle(.red).font(.callout)
                }
                Toggle(String(localized: "Show in menu bar"), isOn: $model.settings.showsMenuBarIcon)
            } footer: {
                if !model.settings.showsMenuBarIcon {
                    Text("To get back to Settings, open Exopen again from the Applications folder.")
                        .foregroundStyle(.secondary)
                }
            }

            Section(String(localized: "Defaults")) {
                DefaultAppPicker(title: String(localized: "Terminal"), kind: .terminal, selection: $model.settings.defaultTerminalID)
                DefaultAppPicker(title: String(localized: "Editor"), kind: .editor, selection: $model.settings.defaultEditorID)
            }

            Section {
                Toggle(String(localized: "Escape spaces and special characters"), isOn: $model.settings.escapesCopiedPaths)
            } header: {
                Text("Copy Path")
            } footer: {
                Text(verbatim: model.settings.escapesCopiedPaths ? #"~/My\ Folder"# : "~/My Folder")
                    .font(.callout.monospaced())
                    .foregroundStyle(.secondary)
            }

            Section {
                LabeledContent {
                    HStack {
                        Text(Bundle.main.versionDescription)
                        Button(String(localized: "Check for Updates")) { updates.checkForUpdates(nil) }
                    }
                } label: {
                    Text(verbatim: "Exopen")
                }
                Toggle(String(localized: "Check for updates automatically"), isOn: $updates.automaticallyChecks)
            }
        }
        .formStyle(.grouped)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            loginItemStatus = LoginItem.status
        }
    }

    private var loginItemBinding: Binding<Bool> {
        Binding {
            loginItemStatus == .enabled || loginItemStatus == .requiresApproval
        } set: { enabled in
            do {
                try LoginItem.setEnabled(enabled)
                loginItemError = nil
            } catch {
                loginItemError = error.localizedDescription
            }
            loginItemStatus = LoginItem.status
        }
    }
}

/// The two setup steps with their state, so what is missing is always visible.
private struct SetupSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Section {
            LabeledContent {
                switch model.setup.finderAccess {
                case .granted?:
                    StatusBadge(text: String(localized: "Allowed"), isDone: true)
                case .denied?:
                    Button(String(localized: "Open System Settings")) { model.setup.openAutomationSettings() }
                case .undetermined?:
                    Button(String(localized: "Allow Access")) { Task { await model.setup.requestFinderAccess() } }
                case nil:
                    ProgressView().controlSize(.small)
                }
            } label: {
                Text("Finder access")
                Text("Lets shortcuts and the menu bar find the Finder selection.")
            }
            LabeledContent {
                if model.setup.isEnablingExtension {
                    ProgressView().controlSize(.small)
                } else if model.setup.extensionNeedsRepair {
                    HStack {
                        Label(String(localized: "Not responding"), systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Button(String(localized: "Repair")) { Task { await model.setup.repairExtension() } }
                    }
                } else if model.setup.extensionEnabled {
                    StatusBadge(text: String(localized: "On"), isDone: true)
                } else {
                    Button(String(localized: "Turn On")) { Task { await model.setup.enableExtension() } }
                }
            } label: {
                Text("Finder extension")
                Text("Adds Exopen to the Finder context menu and toolbar.")
            }
            if !model.hasAppGroup {
                Label(
                    String(localized: "This build isn’t signed with a team, so the extension can’t read these settings."),
                    systemImage: "exclamationmark.triangle"
                )
                .foregroundStyle(.orange)
            }
        } header: {
            HStack {
                Text("Setup")
                Spacer()
                Button(String(localized: "Setup Guide")) {
                    (NSApp.delegate as? AppDelegate)?.showOnboarding()
                }
                .buttonStyle(.link)
                .font(.callout)
            }
        }
        .task { await model.setup.refresh() }
    }
}

extension Bundle {
    var versionDescription: String {
        let version = object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let build = object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(version) (\(build))"
    }
}
