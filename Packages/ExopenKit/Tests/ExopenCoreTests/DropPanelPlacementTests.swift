import CoreGraphics
import Testing
@testable import ExopenCore

@Suite("Drop panel placement")
struct DropPanelPlacementTests {
    let screen = CGRect(x: 0, y: 0, width: 1440, height: 875)
    let size = CGSize(width: 80, height: 300)

    @Test func besideTheWindowWhenThereIsRoom() {
        let window = CGRect(x: 200, y: 200, width: 800, height: 500)
        let frame = DropPanelPlacement.frame(size: size, finderWindow: window, screen: screen)
        #expect(frame.minX == window.maxX + DropPanelPlacement.gap)
        #expect(frame.midY == window.midY)
    }

    @Test func insideTheWindowWhenTheScreenEnds() {
        let window = CGRect(x: 600, y: 200, width: 800, height: 500)   // 40 pt left to the screen's edge
        let frame = DropPanelPlacement.frame(size: size, finderWindow: window, screen: screen)
        #expect(frame.maxX == window.maxX - DropPanelPlacement.gap)
        #expect(window.contains(frame))
    }

    @Test func insideTheScreenWhenTheWindowRunsPastIt() {
        let window = CGRect(x: 1000, y: 200, width: 800, height: 500)
        let frame = DropPanelPlacement.frame(size: size, finderWindow: window, screen: screen)
        #expect(frame.maxX == screen.maxX - DropPanelPlacement.gap)
    }

    @Test func keptOnScreenVertically() {
        let low = CGRect(x: 200, y: -100, width: 800, height: 200)
        #expect(DropPanelPlacement.frame(size: size, finderWindow: low, screen: screen).minY == DropPanelPlacement.margin)
        let high = CGRect(x: 200, y: 800, width: 800, height: 200)
        #expect(DropPanelPlacement.frame(size: size, finderWindow: high, screen: screen).maxY == screen.maxY - DropPanelPlacement.margin)
    }

    @Test func bottomRightCornerWithoutAWindow() {
        let frame = DropPanelPlacement.frame(size: size, finderWindow: nil, screen: screen)
        #expect(frame.maxX == screen.maxX - 2 * DropPanelPlacement.margin)
        #expect(frame.minY == screen.minY + 2 * DropPanelPlacement.margin)
    }
}
