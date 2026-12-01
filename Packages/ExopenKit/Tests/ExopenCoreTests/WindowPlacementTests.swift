import CoreGraphics
import Testing
@testable import ExopenCore

@Suite("Window placement")
struct WindowPlacementTests {
    // A 14-inch MacBook Pro screen: menu bar at the top, Dock at the bottom.
    let visible = CGRect(x: 0, y: 65, width: 1512, height: 883)
    let guide = CGSize(width: 620, height: 540)

    @Test func centeredInTheVisibleArea() {
        let origin = WindowPlacement.centeredOrigin(size: guide, in: visible)
        let frame = CGRect(origin: origin, size: guide)
        #expect(frame.minX - visible.minX == visible.maxX - frame.maxX)
        #expect(abs((frame.minY - visible.minY) - (visible.maxY - frame.maxY)) <= 1)
    }

    @Test func onWholePoints() {
        let origin = WindowPlacement.centeredOrigin(size: CGSize(width: 621, height: 541), in: visible)
        #expect(origin.x == origin.x.rounded() && origin.y == origin.y.rounded())
    }

    @Test func onASecondScreen() {
        // Left of and below the main screen: negative coordinates.
        let second = CGRect(x: -1920, y: -200, width: 1920, height: 1055)
        let frame = CGRect(origin: WindowPlacement.centeredOrigin(size: guide, in: second), size: guide)
        #expect(second.contains(frame))
        #expect(frame.midX == second.midX)
    }

    @Test func aLargerWindowKeepsItsTitleBarVisible() {
        let small = CGRect(x: 0, y: 40, width: 600, height: 500)
        let origin = WindowPlacement.centeredOrigin(size: guide, in: small)
        #expect(origin.x == small.minX)
        #expect(origin.y + guide.height == small.maxY)
    }
}
