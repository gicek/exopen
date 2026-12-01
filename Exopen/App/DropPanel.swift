import AppKit
import ExopenCore
import ExopenPlatform
import os
import SwiftUI

/// Notices file drags anywhere on the Mac, without any permission.
///
/// A global monitor sees mouse drags of every kind (windows, text, files), so it only wakes the check. The
/// drag pasteboard decides: every drag that carries data writes to it, so a change since the mouse went
/// down, holding file URLs, is a file drag. Checked on a real Mac, December 2026.
@MainActor
final class FileDragDetector {
    /// The dragged files, and where the drag began (AppKit screen coordinates).
    var onStart: ([URL], CGPoint) -> Void = { _, _ in }
    var onEnd: () -> Void = {}

    private var monitors: [Any] = []
    private var countAtMouseDown = 0
    private var mouseDownLocation = CGPoint.zero
    private var isDragging = false

    func start() {
        guard monitors.isEmpty else { return }
        let down = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { _ in
            MainActor.assumeIsolated { self.mouseDown() }
        }
        let dragged = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDragged) { _ in
            MainActor.assumeIsolated { self.mouseDragged() }
        }
        let up = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { _ in
            MainActor.assumeIsolated { self.mouseUp() }
        }
        monitors = [down, dragged, up].compactMap { $0 }
    }

    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        if isDragging { mouseUp() }
    }

    private func mouseDown() {
        countAtMouseDown = NSPasteboard(name: .drag).changeCount
        mouseDownLocation = NSEvent.mouseLocation
    }

    private func mouseDragged() {
        let pasteboard = NSPasteboard(name: .drag)
        guard !isDragging, pasteboard.changeCount != countAtMouseDown else { return }
        let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        // Only the first drag event after the pasteboard changed matters: after it, count is current.
        countAtMouseDown = pasteboard.changeCount
        guard !urls.isEmpty else { return }
        isDragging = true
        onStart(urls, mouseDownLocation)
    }

    private func mouseUp() {
        guard isDragging else { return }
        isDragging = false
        onEnd()
    }
}

/// The panel that appears while files are dragged, with the Finder menu's items as drop targets: beside
/// the Finder window the drag came from, otherwise in the bottom-right corner. It never takes focus, so the
/// app the drag started in stays active.
@MainActor
final class DropPanelController {
    private static let logger = Logger(subsystem: "com.gicek.exopen", category: "drop-panel")
    private let model: AppModel
    private let performer: ActionPerformer
    private let detector = FileDragDetector()
    private var panel: NSPanel?
    /// Counts the drags, so the delayed hide of one drag never hides the panel of the next.
    private var generation = 0

    init(model: AppModel, performer: ActionPerformer) {
        self.model = model
        self.performer = performer
        detector.onStart = { [weak self] _, origin in self?.show(dragFrom: origin) }
        detector.onEnd = { [weak self] in self?.hide() }
    }

    /// Follows the setting: detection runs only while the panel is on.
    func update() {
        if model.settings.showsDropPanel { detector.start() } else { detector.stop() }
    }

    private func show(dragFrom origin: CGPoint) {
        generation += 1
        let entries = model.menuEntries()
        guard !entries.isEmpty else { return }
        let panel = panel ?? makePanel()
        self.panel = panel
        let view = DropPanelView(entries: entries) { [weak self] action, urls in
            self?.drop(urls, on: action)
        }
        .environment(model)
        panel.contentView = NSHostingView(rootView: view)
        let size = panel.contentView?.fittingSize ?? .zero
        // A drag out of a Finder window: beside that window (inside it where the screen ends). Any other
        // drag, from the Desktop or another app: the bottom-right corner of its screen, clear of the Dock.
        let window = FinderWindows.frame(at: origin)
        let anchor = window.map { CGPoint(x: $0.midX, y: $0.midY) } ?? origin
        let screen = NSScreen.screens.first { $0.frame.contains(anchor) } ?? NSScreen.main
        let frame = DropPanelPlacement.frame(size: size, finderWindow: window, screen: screen?.visibleFrame ?? .zero)
        panel.setFrame(frame, display: true)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.15
            panel.animator().alphaValue = 1
        }
    }

    private func hide() {
        let current = generation
        // The drop is delivered just after the mouse goes up; let it arrive first.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self, let panel, self.generation == current else { return }
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.15
                panel.animator().alphaValue = 0
            } completionHandler: {
                MainActor.assumeIsolated { panel.orderOut(nil) }
            }
        }
    }

    private func drop(_ urls: [URL], on action: ActionID) {
        Self.logger.info("Dropped \(urls.count) item(s) on \(action.rawValue, privacy: .public)")
        Task { await performer.perform(action, paths: urls) }
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: true)
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        return panel
    }
}

/// The panel's measurements in points, shared with the DMG background (Exopen/App/DMGBackground.swift),
/// which draws the same panel around the Applications folder.
enum DropPanelStyle {
    static let iconSize: CGFloat = 40
    static let tileSize = CGSize(width: 64, height: 58)
    static let tileCornerRadius: CGFloat = 14
    static let padding = CGSize(width: 6, height: 8)
    static let cornerRadius: CGFloat = 22
    /// The tile under the drag: accent color at this opacity.
    static let targetedOpacity = 0.2
}

/// The panel's content: a column of icons, one per menu item. The one dragged over grows.
struct DropPanelView: View {
    @Environment(AppModel.self) private var model
    let entries: [MenuEntry]
    let drop: (ActionID, [URL]) -> Void
    @State private var targeted: ActionID?

    init(entries: [MenuEntry], targeted: ActionID? = nil, drop: @escaping (ActionID, [URL]) -> Void) {
        self.entries = entries
        self.drop = drop
        _targeted = State(initialValue: targeted)
    }

    var body: some View {
        VStack(spacing: 2) {
            ForEach(entries, id: \.action) { entry in
                DropTile(entry: entry, isTargeted: targeted == entry.action) { urls in
                    drop(entry.action, urls)
                } onTarget: { isTargeted in
                    if isTargeted { targeted = entry.action } else if targeted == entry.action { targeted = nil }
                }
            }
        }
        .padding(.vertical, DropPanelStyle.padding.height)
        .padding(.horizontal, DropPanelStyle.padding.width)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: DropPanelStyle.cornerRadius))
        .overlay(RoundedRectangle(cornerRadius: DropPanelStyle.cornerRadius).strokeBorder(.white.opacity(0.18)))
    }
}

/// One drop target: an icon that grows while something is dragged over it.
private struct DropTile: View {
    @Environment(AppModel.self) private var model
    let entry: MenuEntry
    let isTargeted: Bool
    let drop: ([URL]) -> Void
    let onTarget: (Bool) -> Void

    var body: some View {
        icon
            .frame(width: DropPanelStyle.iconSize, height: DropPanelStyle.iconSize)
            .scaleEffect(isTargeted ? 1.3 : 1)
            .shadow(color: .black.opacity(isTargeted ? 0.28 : 0), radius: 8, y: 4)
        .frame(width: DropPanelStyle.tileSize.width, height: DropPanelStyle.tileSize.height)
        .background(
            RoundedRectangle(cornerRadius: DropPanelStyle.tileCornerRadius)
                .fill(Color.accentColor.opacity(isTargeted ? DropPanelStyle.targetedOpacity : 0))
        )
        .animation(.spring(response: 0.28, dampingFraction: 0.6), value: isTargeted)
        .contentShape(Rectangle())
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter(\.isFileURL)
            guard !files.isEmpty else { return false }
            drop(files)
            return true
        } isTargeted: { onTarget($0) }
        .help(entry.title.localized)
        .accessibilityLabel(Text(entry.title.localized))
    }

    @ViewBuilder private var icon: some View {
        if let image = model.icon(for: entry.app, size: DropPanelStyle.iconSize) {
            Image(nsImage: image)
        } else {
            Image(systemName: "doc.on.doc")
                .font(.system(size: 24))
                .foregroundStyle(.secondary)
        }
    }
}
