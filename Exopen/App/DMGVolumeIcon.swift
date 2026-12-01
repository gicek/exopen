#if DEBUG
import AppKit

/// The icon of the mounted Exopen volume: this Mac's removable disk icon (what a mounted DMG shows by
/// default) with Exopen's app icon in place of its download arrow.
///
/// `make dmg-art` writes it to design/dmg (volume.icns, and volume.png for review; committed). The logo is
/// design/logo/exopen-appicon-1024.svg, which Scripts/make_marks.py generates.
@MainActor
enum DMGVolumeIcon {
    /// Same path on macOS 14 and later.
    static let diskIcon = URL(filePath: "/System/Library/Extensions/IOStorageFamily.kext/Contents/Resources/Removable.icns")
    private static let size = 1024
    /// The download arrow on the disk face, in pixels from the top left at 1024 px.
    private static let arrow = (minX: 330, maxX: 694, minY: 262, maxY: 660)
    /// The logo's width on the disk, and the center of the disk face it sits on.
    private static let logoWidth: CGFloat = 440
    private static let faceCenter = CGPoint(x: 512, y: 452)

    static func render(to folder: URL, logo: URL) throws {
        guard let disk = NSImage(contentsOf: diskIcon) else { throw CocoaError(.fileReadNoSuchFile) }
        guard let mark = NSImage(contentsOf: logo) else { throw CocoaError(.fileReadNoSuchFile) }
        let rep = bitmap(size)
        draw(into: rep) { disk.draw(in: NSRect(x: 0, y: 0, width: size, height: size)) }
        eraseArrow(in: rep)

        // The logo, cropped to what it draws, centered on the face with a soft shadow below it.
        let markRep = bitmap(size)
        draw(into: markRep) { mark.draw(in: NSRect(x: 0, y: 0, width: size, height: size)) }
        let bounds = opaqueBounds(of: markRep)
        let scale = logoWidth / bounds.width
        let target = NSRect(
            x: faceCenter.x - bounds.width * scale / 2,
            y: CGFloat(size) - faceCenter.y - bounds.height * scale / 2,
            width: bounds.width * scale, height: bounds.height * scale
        )
        draw(into: rep) {
            let shadow = NSShadow()
            shadow.shadowColor = .black.withAlphaComponent(0.28)
            shadow.shadowBlurRadius = 14
            shadow.shadowOffset = NSSize(width: 0, height: -10)
            shadow.set()
            markRep.draw(in: target, from: bounds, operation: .sourceOver, fraction: 1, respectFlipped: false, hints: nil)
        }

        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try png(rep).write(to: folder.appending(path: "volume.png"))
        try writeICNS(rep, to: folder.appending(path: "volume.icns"))
    }

    /// Fills each row of the arrow's box by interpolating between the clean pixels on either side: the
    /// disk face has only a faint horizontal gradient. Works on the raw bytes, since a round trip through
    /// NSColor converts color spaces and leaves a visible box.
    private static func eraseArrow(in rep: NSBitmapImageRep) {
        guard let data = rep.bitmapData else { return }
        let rowBytes = rep.bytesPerRow, pixelBytes = rep.bitsPerPixel / 8
        let span = Double(arrow.maxX - arrow.minX)
        for y in arrow.minY..<arrow.maxY {
            let row = data + y * rowBytes
            let left = row + arrow.minX * pixelBytes, right = row + arrow.maxX * pixelBytes
            for x in (arrow.minX + 1)..<arrow.maxX {
                let t = Double(x - arrow.minX) / span
                let pixel = row + x * pixelBytes
                for channel in 0..<pixelBytes {
                    pixel[channel] = UInt8((Double(left[channel]) * (1 - t) + Double(right[channel]) * t).rounded())
                }
            }
        }
    }

    /// The rectangle of pixels that aren't transparent, in the bitmap's drawing coordinates (bottom left).
    private static func opaqueBounds(of rep: NSBitmapImageRep) -> NSRect {
        var minX = rep.pixelsWide, minY = rep.pixelsHigh, maxX = 0, maxY = 0
        for y in 0..<rep.pixelsHigh {
            for x in 0..<rep.pixelsWide where (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.01 {
                minX = min(minX, x); maxX = max(maxX, x)
                minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        return NSRect(x: minX, y: rep.pixelsHigh - 1 - maxY, width: maxX - minX + 1, height: maxY - minY + 1)
    }

    /// An iconset at every size iconutil expects, turned into one icns.
    private static func writeICNS(_ rep: NSBitmapImageRep, to url: URL) throws {
        let iconset = FileManager.default.temporaryDirectory.appending(path: "volume-\(UUID().uuidString).iconset")
        try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: iconset) }
        for base in [16, 32, 128, 256, 512] {
            for (factor, suffix) in [(1, ""), (2, "@2x")] {
                let pixels = base * factor
                let small = bitmap(pixels)
                draw(into: small) { rep.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels)) }
                try png(small).write(to: iconset.appending(path: "icon_\(base)x\(base)\(suffix).png"))
            }
        }
        let iconutil = Process()
        iconutil.executableURL = URL(filePath: "/usr/bin/iconutil")
        iconutil.arguments = ["-c", "icns", iconset.path(percentEncoded: false), "-o", url.path(percentEncoded: false)]
        try iconutil.run()
        iconutil.waitUntilExit()
        guard iconutil.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
    }

    private static func bitmap(_ pixels: Int) -> NSBitmapImageRep {
        NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
    }

    private static func draw(into rep: NSBitmapImageRep, _ body: () -> Void) {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        body()
        NSGraphicsContext.restoreGraphicsState()
    }

    private static func png(_ rep: NSBitmapImageRep) throws -> Data {
        guard let data = rep.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
        return data
    }
}
#endif
