#if DEBUG
import AppKit
import SwiftUI

/// The DMG window's background. Exopen sits on the left; on the right is the drop panel that appears
/// while files are dragged, scaled to the DMG's icons, with the Applications folder in its tile. Installing
/// is the same gesture as opening files with Exopen: drag onto the panel.
///
/// `make dmg-art` renders it into design/dmg (background.png and background@2x.png, committed), with the
/// volume icon (DMGVolumeIcon). Finder
/// draws the real icons on top, at the positions in Scripts/dmg_settings.py, which must match `Layout`.
struct DMGBackground: View {
    enum Layout {
        static let size = CGSize(width: 700, height: 400)
        static let iconSize: CGFloat = 128
        static let app = CGPoint(x: 170, y: 190)
        static let applications = CGPoint(x: 510, y: 190)
        /// From the drop panel's icons to the DMG's.
        static let scale = iconSize / DropPanelStyle.iconSize
        /// Finder puts the 13 pt name under each icon; the tile is centered on the icon and its name.
        static let labelAllowance: CGFloat = 10
    }

    /// systemBlue in the light appearance, fixed so the art doesn't follow the accent color of the Mac
    /// that renders it.
    private static let accent = Color(red: 0, green: 122 / 255, blue: 1)

    var body: some View {
        ZStack {
            backdrop
            trail
            panel.position(x: Layout.applications.x, y: Layout.applications.y + Layout.labelAllowance)
        }
        .frame(width: Layout.size.width, height: Layout.size.height)
        .environment(\.colorScheme, .light)
    }

    /// A soft desktop, the kind of background the real panel floats over.
    private var backdrop: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.965, green: 0.972, blue: 0.99), Color(red: 0.9, green: 0.925, blue: 0.97)],
                startPoint: .top, endPoint: .bottom
            )
            RadialGradient(
                colors: [Color.indigo.opacity(0.16), .clear],
                center: unit(Layout.applications), startRadius: 0, endRadius: 280
            )
            RadialGradient(
                colors: [Color.teal.opacity(0.1), .clear],
                center: unit(Layout.app), startRadius: 0, endRadius: 220
            )
        }
    }

    /// The drop panel with one tile, highlighted as it is while files are dragged over it.
    private var panel: some View {
        let scale = Layout.scale
        let outline = RoundedRectangle(cornerRadius: DropPanelStyle.cornerRadius * scale)
        return RoundedRectangle(cornerRadius: DropPanelStyle.tileCornerRadius * scale)
            .fill(Self.accent.opacity(DropPanelStyle.targetedOpacity))
            .frame(width: DropPanelStyle.tileSize.width * scale, height: DropPanelStyle.tileSize.height * scale)
            .padding(.horizontal, DropPanelStyle.padding.width * scale)
            .padding(.vertical, DropPanelStyle.padding.height * scale)
            // The panel's material over a light desktop, which a still image can only approximate.
            .background(outline.fill(.white.opacity(0.6)))
            .overlay(outline.strokeBorder(.white.opacity(0.9)))
            .shadow(color: .black.opacity(0.12), radius: 28, y: 12)
    }

    /// The path of a drag from Exopen to the panel: dots growing stronger, then a chevron.
    private var trail: some View {
        let y = Layout.applications.y
        let start = Layout.app.x + Layout.iconSize / 2 + 26
        let end = Layout.applications.x - DropPanelStyle.tileSize.width * Layout.scale / 2 - 44
        let count = 6
        return ZStack {
            ForEach(0..<count, id: \.self) { index in
                let progress = Double(index) / Double(count - 1)
                Circle()
                    .fill(Self.accent.opacity(0.2 + 0.7 * progress))
                    .frame(width: 8, height: 8)
                    .position(x: start + (end - start - 16) * progress, y: y)
            }
            Path { path in
                path.move(to: CGPoint(x: end - 4, y: y - 10))
                path.addLine(to: CGPoint(x: end + 6, y: y))
                path.addLine(to: CGPoint(x: end - 4, y: y + 10))
            }
            .stroke(Self.accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
        }
    }

    private func unit(_ point: CGPoint) -> UnitPoint {
        UnitPoint(x: point.x / Layout.size.width, y: point.y / Layout.size.height)
    }

    /// Writes background.png and background@2x.png, both sized in points so dmgbuild can pair them.
    @MainActor
    static func render(to folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (scale, name) in [(1.0, "background.png"), (2.0, "background@2x.png")] {
            let renderer = ImageRenderer(content: DMGBackground())
            renderer.scale = scale
            guard let image = renderer.cgImage else { throw CocoaError(.fileWriteUnknown) }
            let rep = NSBitmapImageRep(cgImage: image)
            rep.size = Layout.size
            guard let png = rep.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
            try png.write(to: folder.appending(path: name))
        }
    }
}
#endif
