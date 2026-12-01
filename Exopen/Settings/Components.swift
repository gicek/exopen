import ExopenCore
import SwiftUI

/// An app's icon and name, as used in pickers and lists.
struct AppLabel: View {
    @Environment(AppModel.self) private var model
    let app: AppDescriptor

    var body: some View {
        Label {
            Text(app.name)
        } icon: {
            AppIcon(app: app)
        }
    }
}

struct AppIcon: View {
    @Environment(AppModel.self) private var model
    let app: AppDescriptor?
    var size: CGFloat = 16

    var body: some View {
        if let image = model.icon(for: app, size: size) {
            Image(nsImage: image)
        } else {
            Image(systemName: "app.dashed")
                .frame(width: size, height: size)
                .foregroundStyle(.secondary)
        }
    }
}

/// Picker for the default terminal or editor: installed apps of the kind, with icons.
struct DefaultAppPicker: View {
    @Environment(AppModel.self) private var model
    let title: String
    let kind: AppKind
    @Binding var selection: String?

    var body: some View {
        Picker(title, selection: $selection) {
            ForEach(model.pickerApps(kind, including: selection)) { app in
                AppLabel(app: app).tag(Optional(app.id))
            }
        }
    }
}

extension AppKind {
    var label: String {
        switch self {
        case .terminal: String(localized: "Terminal")
        case .editor: String(localized: "Editor")
        }
    }
}

extension AppModel {
    /// How an action is listed in Settings.
    func title(for action: ActionID) -> String {
        let catalog = catalog
        switch action {
        case .defaultTerminal:
            return settings.defaultTerminalID.flatMap(catalog.app(id:))?.name ?? "–"
        case .defaultEditor:
            return settings.defaultEditorID.flatMap(catalog.app(id:))?.name ?? "–"
        case .copyPath:
            return MenuEntry.Title.copyPath.localized
        case .app(let id):
            return catalog.app(id: id)?.name ?? id
        case .command(let id):
            return catalog.command(id: id)?.name ?? id
        }
    }

    func subtitle(for action: ActionID) -> String {
        let catalog = catalog
        switch action {
        case .defaultTerminal:
            return String(localized: "Default Terminal")
        case .defaultEditor:
            return String(localized: "Default Editor")
        case .copyPath:
            return ""
        case .app(let id):
            if id == settings.defaultTerminalID { return String(localized: "Default Terminal") }
            if id == settings.defaultEditorID { return String(localized: "Default Editor") }
            return catalog.app(id: id)?.kind.label ?? ""
        case .command(let id):
            let terminal = catalog.command(id: id).flatMap { catalog.app(id: $0.terminalID) }?.name ?? "–"
            return String(localized: "Command in \(terminal)")
        }
    }

    /// Whether the item is the current default terminal or editor.
    func isDefault(_ action: ActionID) -> Bool {
        switch action {
        case .defaultTerminal, .defaultEditor: true
        case .app(let id): id == settings.defaultTerminalID || id == settings.defaultEditorID
        case .command, .copyPath: false
        }
    }

    func iconApp(for action: ActionID) -> AppDescriptor? {
        let resolved = try? catalog.resolve(action, settings: settings)
        switch resolved {
        case .open(let app)?, .run(_, let app)?: return app
        case .copyPath?, nil: return nil
        }
    }
}

/// The + and − buttons under a list, in the style of System Settings.
struct ListEditButtons<AddMenu: View>: View {
    let canRemove: Bool
    /// Why − is disabled although something is selected; shown as its tooltip.
    var removeHelp: String? = nil
    let remove: () -> Void
    @ViewBuilder let add: () -> AddMenu

    var body: some View {
        HStack(spacing: 0) {
            add()
                .frame(width: 24, height: 20)
            Divider().frame(height: 14)
            Button(action: remove) {
                Image(systemName: "minus").frame(width: 24, height: 20)
            }
            .disabled(!canRemove)
            .help(removeHelp ?? "")
            Spacer()
        }
        .buttonStyle(.borderless)
    }
}

/// A hand-drawn arrow from the middle of an empty list down to its + button: where to start.
/// The overlay's bottom-left corner sits on the + button.
struct EmptyListArrow: View {
    static let size = CGSize(width: 230, height: 150)

    var body: some View {
        Canvas { context, _ in
            var line = Path()
            line.move(to: CGPoint(x: 222, y: 16))
            line.addCurve(to: CGPoint(x: 164, y: 24), control1: CGPoint(x: 204, y: 9), control2: CGPoint(x: 182, y: 12))
            // The little loop of a quick pen stroke: down, round to the right and back up across itself.
            line.addCurve(to: CGPoint(x: 158, y: 50), control1: CGPoint(x: 152, y: 31), control2: CGPoint(x: 146, y: 46))
            line.addCurve(to: CGPoint(x: 172, y: 36), control1: CGPoint(x: 168, y: 54), control2: CGPoint(x: 176, y: 45))
            line.addCurve(to: CGPoint(x: 132, y: 27), control1: CGPoint(x: 168, y: 27), control2: CGPoint(x: 150, y: 24))
            line.addCurve(to: CGPoint(x: 20, y: 140), control1: CGPoint(x: 72, y: 32), control2: CGPoint(x: 24, y: 86))

            var head = Path()
            head.move(to: CGPoint(x: 9, y: 127))
            head.addLine(to: CGPoint(x: 20, y: 141))
            head.addLine(to: CGPoint(x: 32, y: 128))

            let ink = GraphicsContext.Shading.color(.primary.opacity(0.55))
            let pen = StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)
            context.stroke(line, with: ink, style: pen)
            context.stroke(head, with: ink, style: pen)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
