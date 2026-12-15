import AppKit
import SwiftUI

struct AboutPane: View {
    @Environment(UpdateController.self) private var updates

    var body: some View {
        @Bindable var updates = updates
        Form {
            Section {
                HStack(spacing: 16) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 72, height: 72)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: "Exopen").font(.title2.weight(.semibold))
                        Text("Version \(Bundle.main.versionDescription)")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .textSelection(.enabled)
                        Text(verbatim: Bundle.main.copyright).font(.footnote).foregroundStyle(.tertiary)
                    }
                }
                .padding(.vertical, 6)
            }

            Section(String(localized: "Updates")) {
                Toggle(isOn: $updates.automaticallyChecks) {
                    Text("Check for updates automatically")
                    Text("Exopen asks GitHub for a newer version. Nothing about you or your Mac is sent.")
                }
                LabeledContent(String(localized: "Check now")) {
                    Button(String(localized: "Check for Updates")) { updates.checkForUpdates(nil) }
                }
            }
        }
        .formStyle(.grouped)
    }
}

extension Bundle {
    var versionDescription: String {
        let version = object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let build = object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(version) (\(build))"
    }

    var copyright: String {
        object(forInfoDictionaryKey: "NSHumanReadableCopyright") as? String ?? ""
    }
}
