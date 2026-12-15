import AppKit
import SwiftUI

/// The content of the settings window: the panes in a column on the left, and the selected pane's form
/// beside it.
struct SettingsView: View {
    /// The whole window: its content runs under the title bar.
    static let size = CGSize(width: 780, height: 600)
    static let sidebarWidth: CGFloat = 200

    @State private var pane = SettingsPane.general
    @State private var hovered: SettingsPane?

    var body: some View {
        // Only the sidebar's material and the divider run under the title bar; the rows and the form stay
        // in the safe area, below the window buttons.
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(SettingsPane.allCases) { row($0) }
            }
            .padding(.horizontal, 10)
            .padding(.top, 16)
            .frame(width: Self.sidebarWidth)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(SidebarMaterial().ignoresSafeArea())
            Divider().ignoresSafeArea()
            Group {
                switch pane {
                case .general: GeneralPane()
                case .finder: FinderPane()
                case .shortcuts: ShortcutsPane()
                case .apps: AppsPane()
                case .about: AboutPane()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .softTopEdge()
            .clipped()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func row(_ item: SettingsPane) -> some View {
        Button {
            pane = item
        } label: {
            // Symbols differ in width; a fixed slot keeps the titles in one column.
            HStack(spacing: 8) {
                Image(systemName: item.symbol).frame(width: 20).accessibilityHidden(true)
                Text(item.title)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .background(
            pane == item ? Color.accentColor.opacity(0.2) : hovered == item ? Color.primary.opacity(0.06) : .clear,
            in: .rect(cornerRadius: 8, style: .continuous)
        )
        .onHover { inside in
            if inside { hovered = item } else if hovered == item { hovered = nil }
        }
        .accessibilityAddTraits(pane == item ? .isSelected : [])
    }
}

enum SettingsPane: String, CaseIterable, Identifiable {
    case general, finder, shortcuts, apps, about

    var id: Self { self }

    var title: String {
        switch self {
        case .general: String(localized: "General")
        case .finder: String(localized: "Finder")
        case .shortcuts: String(localized: "Shortcuts")
        case .apps: String(localized: "Apps")
        case .about: String(localized: "About")
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .finder: "folder"
        case .shortcuts: "keyboard"
        case .apps: "square.grid.2x2"
        case .about: "info.circle"
        }
    }
}

/// The sidebar material of system windows, which shows the desktop behind the window. SwiftUI's
/// materials only blur what is inside the window.
private struct SidebarMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .sidebar
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

private extension View {
    /// Fades a scrolled form softly under the title bar. Earlier systems have no such effect.
    @ViewBuilder
    func softTopEdge() -> some View {
        if #available(macOS 26.0, *) { scrollEdgeEffectStyle(.soft, for: .top) } else { self }
    }
}
