#if DEBUG
import AppKit
import os
import SwiftUI

/// Renders the setup guide's pages and the toolbar animation's frames to PNG files, for checking them
/// without clicking through and for documentation images:
///
///     open build/debug/Exopen.app --args -ExopenRenderOnboarding /tmp/onboarding
///
/// and the DMG's window background and volume icon (`make dmg-art`):
///
///     open build/debug/Exopen.app --args -ExopenRenderDMGArt design/dmg \
///         -ExopenDMGLogo design/logo/exopen-appicon-1024.svg
///
/// Debug builds only. The app quits when done.
@MainActor
enum DebugRendering {
    static func renderIfRequested(model: AppModel) -> Bool {
        if let path = UserDefaults.standard.string(forKey: "ExopenRenderDMGArt") {
            let folder = URL(filePath: path, directoryHint: .isDirectory)
            do {
                try DMGBackground.render(to: folder)
                let logo = UserDefaults.standard.string(forKey: "ExopenDMGLogo") ?? ""
                try DMGVolumeIcon.render(to: folder, logo: URL(filePath: logo))
            } catch {
                Logger(subsystem: "com.gicek.exopen", category: "debug-rendering")
                    .error("Rendering the DMG art failed: \(error)")
            }
            return true
        }
        guard let path = UserDefaults.standard.string(forKey: "ExopenRenderOnboarding") else { return false }
        let folder = URL(filePath: path, directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        for step in OnboardingView.Step.allCases {
            let page = OnboardingView(initialStep: step, finish: {}, openSettings: {}).environment(model)
            save(page, size: OnboardingView.size, to: folder.appending(path: "step-\(step.rawValue + 1).png"))
        }
        // The empty menu-items list with its arrow, as in Settings › Finder.
        let emptyList = VStack(alignment: .leading, spacing: 8) {
            RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .controlBackgroundColor))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.separator))
                .settingsListHeight(rows: 0)
                .overlay(alignment: .bottomLeading) { EmptyListArrow().offset(EmptyListArrow.offset) }
            ListEditButtons(canRemove: false, remove: {}) { Image(systemName: "plus") }
        }
        .padding(20)
        .environment(model)
        save(emptyList, size: CGSize(width: 560, height: 180), to: folder.appending(path: "empty-menu-items.png"))

        // The drop panel, idle and with a drag over its first item.
        let entries = model.menuEntries()
        for (name, targeted) in [("drop-panel.png", nil), ("drop-panel-targeted.png", entries.first?.action)] {
            let panel = DropPanelView(entries: entries, targeted: targeted) { _, _ in }
                .environment(model)
                .padding(30)
                .background(LinearGradient(colors: [.indigo.opacity(0.5), .teal.opacity(0.4)], startPoint: .topLeading, endPoint: .bottomTrailing))
            save(panel, size: CGSize(width: 160, height: 320), to: folder.appending(path: name))
        }

        let scale = 0.5
        for tenth in stride(from: 0, through: 85, by: 5) {
            let time = Double(tenth) / 10
            let frame = ToolbarAnimation.Scene(time: time, scale: scale)
            let size = CGSize(width: ToolbarAnimation.canvas.width * scale, height: ToolbarAnimation.canvas.height * scale)
            save(frame, size: size, to: folder.appending(path: String(format: "toolbar-%04.1f.png", time)))
        }
        return true
    }

    /// Draws through an NSHostingView, so AppKit-backed controls (buttons, pickers) render as they do on
    /// screen, at 2×.
    private static func save(_ view: some View, size: CGSize, to url: URL) {
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height).background(Color(nsColor: .windowBackgroundColor)))
        host.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        host.display()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}
#endif
