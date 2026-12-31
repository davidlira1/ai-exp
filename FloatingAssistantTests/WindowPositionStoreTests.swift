import CoreGraphics
import XCTest
@testable import FloatingAssistant

final class WindowPositionStoreTests: XCTestCase {
    func testDefaultOriginPlacesWindowNearRightEdgeAndVerticallyCentered() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let windowSize = CGSize(width: 280, height: 280)

        let origin = WindowPositionStore.defaultOrigin(
            windowSize: windowSize,
            screenFrame: screen,
            margin: 36
        )

        XCTAssertEqual(origin.x, 1440 - 280 - 36)
        XCTAssertEqual(origin.y, (900 - 280) / 2)
    }

    func testClampLeavesVisibleOriginUnchanged() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let origin = CGPoint(x: 1100, y: 300)

        let clamped = WindowPositionStore.clampedOrigin(
            origin: origin,
            windowSize: CGSize(width: 280, height: 280),
            screenFrames: [screen],
            minimumVisibleLength: 48
        )

        XCTAssertEqual(clamped, origin)
    }

    func testClampRecoversWindowDraggedCompletelyOffscreen() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let windowSize = CGSize(width: 280, height: 280)
        let offscreen = CGPoint(x: 2000, y: -400)

        let clamped = WindowPositionStore.clampedOrigin(
            origin: offscreen,
            windowSize: windowSize,
            screenFrames: [screen],
            minimumVisibleLength: 48
        )

        let windowRect = CGRect(origin: clamped, size: windowSize)
        XCTAssertTrue(
            WindowPositionStore.isSufficientlyVisible(
                windowRect,
                on: screen,
                minimumVisibleLength: 48
            )
        )
    }

    func testClampKeepsWindowOnSecondaryDisplayWhenAlreadyVisibleThere() {
        let primary = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let secondary = CGRect(x: 1440, y: 0, width: 1280, height: 800)
        let origin = CGPoint(x: 1600, y: 200)

        let clamped = WindowPositionStore.clampedOrigin(
            origin: origin,
            windowSize: CGSize(width: 280, height: 280),
            screenFrames: [primary, secondary],
            minimumVisibleLength: 48
        )

        XCTAssertEqual(clamped, origin)
    }

    func testPersistenceRoundTrip() {
        let suiteName = "floatingAssistant.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = WindowPositionStore(defaults: defaults)
        XCTAssertNil(store.loadOrigin())

        store.save(origin: CGPoint(x: 321.5, y: 654.25))
        XCTAssertEqual(store.loadOrigin(), CGPoint(x: 321.5, y: 654.25))

        store.clear()
        XCTAssertNil(store.loadOrigin())
    }
}
