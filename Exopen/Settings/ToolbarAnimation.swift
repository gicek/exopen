import AppKit
import SwiftUI

/// Shows how to add the Exopen toolbar button: right-click the toolbar, choose Customize Toolbar…, drag
/// Exopen into the toolbar. Built from crops of real Finder screenshots (the `Onboarding*` images, all
/// taken right of the sidebar) and a pointer driven by a timeline. With Reduce Motion it shows the
/// customization sheet without moving.
struct ToolbarAnimation: View {
    /// The three steps, for the captions under the animation.
    enum Phase: Int, CaseIterable {
        case rightClick, chooseCustomize, drag
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var phase: Phase

    /// The crops are 1096 × 600 px (@2x); positions below are in those pixels.
    static let canvas = CGSize(width: 1096, height: 600)
    static let duration = 9.0

    var body: some View {
        Group {
            if reduceMotion {
                Image(.onboardingCustomize).resizable()
            } else {
                TimelineView(.animation) { context in
                    let time = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: Self.duration)
                    GeometryReader { geometry in
                        Scene(time: time, scale: geometry.size.width / Self.canvas.width)
                    }
                    .onChange(of: Self.phase(at: time)) { _, newPhase in phase = newPhase }
                }
            }
        }
        .aspectRatio(Self.canvas.width / Self.canvas.height, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator))
        .accessibilityElement()
        .accessibilityLabel(Text("Right-click the Finder toolbar, choose Customize Toolbar…, then drag Exopen into the toolbar."))
    }

    static func phase(at time: Double) -> Phase {
        switch time {
        case ..<Timing.leaveToolbar: .rightClick
        case ..<Timing.sheetMoveToItem: .chooseCustomize
        default: .drag
        }
    }

    /// When things happen, in seconds from the start of the loop.
    enum Timing {
        static let rightClick = 1.1
        static let menuShown = 1.2
        static let leaveToolbar = 1.4
        static let menuHighlight = 2.1
        static let sheetShown = 2.7
        static let sheetMoveToItem = 3.0
        static let grab = 3.9
        static let drop = 5.5
        static let finished = 5.9
    }

    /// Where the item is dropped: between Group and Share. The final screenshot shows it settled there.
    static let dropPoint = CGPoint(x: 806, y: 36)

    /// Pointer path: (time, x, y) in canvas pixels; eased between points.
    static let pointerPath: [(Double, CGFloat, CGFloat)] = [
        (0.0, 700, 420), (1.0, 110, 28), (Timing.leaveToolbar, 110, 28), (Timing.menuHighlight, 200, 191),
        (Timing.sheetMoveToItem, 200, 191), (3.8, 442, 476), (Timing.grab + 0.2, 442, 476), (Timing.drop, dropPoint.x, dropPoint.y),
        (6.1, dropPoint.x, dropPoint.y), (7.0, 760, 360), (Self.duration, 760, 360),
    ]

    static func pointer(at time: Double) -> CGPoint {
        guard let next = pointerPath.firstIndex(where: { $0.0 > time }), next > 0 else {
            let last = pointerPath.last!
            return CGPoint(x: last.1, y: last.2)
        }
        let (t0, x0, y0) = pointerPath[next - 1]
        let (t1, x1, y1) = pointerPath[next]
        let progress = ease((time - t0) / (t1 - t0))
        return CGPoint(x: x0 + (x1 - x0) * progress, y: y0 + (y1 - y0) * progress)
    }

    static func ease(_ value: Double) -> CGFloat {
        let t = min(max(value, 0), 1)
        return CGFloat(t * t * (3 - 2 * t))
    }

    /// 0 → 1 over `fade` seconds starting at `start`.
    static func fadeIn(_ time: Double, at start: Double, fade: Double = 0.25) -> Double {
        min(max((time - start) / fade, 0), 1)
    }

    struct Scene: View {
        let time: Double
        let scale: CGFloat

        var body: some View {
            let menu = fadeIn(time, at: Timing.menuShown, fade: 0.12) * (1 - fadeIn(time, at: Timing.sheetShown))
            // The sheet and the final toolbar have their buttons in different places: switch quickly so
            // they never show half and half.
            let sheet = fadeIn(time, at: Timing.sheetShown) * (1 - fadeIn(time, at: Timing.finished, fade: 0.1))
            let pointer = ToolbarAnimation.pointer(at: time)
            let carrying = time >= Timing.grab && time < Timing.drop
            let dropped = time >= Timing.drop && time < Timing.finished + 0.1
            let finished = fadeIn(time, at: Timing.finished, fade: 0.1)

            ZStack(alignment: .topLeading) {
                Image(.onboardingToolbar).resizable()
                Image(.onboardingToolbarMenu).resizable().opacity(menu)
                if time >= Timing.menuHighlight && time < Timing.sheetShown {
                    highlight.opacity(menu)
                }
                Image(.onboardingCustomize).resizable().opacity(sheet)
                // Finder after the drop: Exopen in the toolbar, the buttons beside it moved over.
                Image(.onboardingToolbarAdded).resizable().opacity(finished)
                if dropped {
                    item(at: ToolbarAnimation.dropPoint).opacity(1 - finished)
                } else if carrying {
                    // Finder's own drag image, lifted with its shadow. Its button sits 16 px above the
                    // image's center; the pointer holds the button's center.
                    Image(.onboardingToolbarItemDragged)
                        .resizable()
                        .frame(width: 306 * scale, height: 286 * scale)
                        .position(x: pointer.x * scale, y: (pointer.y + 4 + 16) * scale)
                }
                click(at: Timing.rightClick, pointer: pointer)
                click(at: Timing.sheetShown - 0.25, pointer: pointer)
                click(at: Timing.grab, pointer: pointer)
                Pointer(scale: scale).position(x: pointer.x * scale, y: pointer.y * scale)
            }
            .frame(width: canvas.width * scale, height: canvas.height * scale, alignment: .topLeading)
        }

        /// The "Customize Toolbar…" row, highlighted as in a real menu.
        private var highlight: some View {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 8 * scale).fill(Color(nsColor: .controlAccentColor))
                Text(verbatim: "Customize Toolbar…")
                    .font(.system(size: 24 * scale))
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(.white)
                    .padding(.leading, 42 * scale)
            }
            .frame(width: 277 * scale, height: 42 * scale)
            .offset(x: 103 * scale, y: 170 * scale)
        }

        private func item(at center: CGPoint) -> some View {
            Image(.onboardingToolbarItem)
                .resizable()
                .frame(width: 94 * scale, height: 76 * scale)
                .position(x: center.x * scale, y: center.y * scale)
        }

        /// A ring that expands and fades where the pointer clicks.
        @ViewBuilder
        private func click(at start: Double, pointer: CGPoint) -> some View {
            let progress = (time - start) / 0.45
            if progress >= 0 && progress <= 1 {
                Circle()
                    .stroke(Color(nsColor: .controlAccentColor), lineWidth: 3 * scale)
                    .frame(width: (20 + 50 * progress) * scale, height: (20 + 50 * progress) * scale)
                    .opacity(1 - progress)
                    .position(x: pointer.x * scale, y: pointer.y * scale)
            }
        }
    }

    /// The system arrow pointer, its hot spot on the position.
    private struct Pointer: View {
        let scale: CGFloat

        var body: some View {
            let cursor = NSCursor.arrow
            let size = cursor.image.size
            // The screenshots are @2x: a 1 pt pointer covers 2 canvas pixels.
            let factor = 2 * scale
            Image(nsImage: cursor.image)
                .resizable()
                .frame(width: size.width * factor, height: size.height * factor)
                .offset(x: (size.width / 2 - cursor.hotSpot.x) * factor, y: (size.height / 2 - cursor.hotSpot.y) * factor)
        }
    }
}
