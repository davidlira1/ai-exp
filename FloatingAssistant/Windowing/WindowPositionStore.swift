import CoreGraphics
import Foundation

/// Persists the floating window origin and keeps it reachable on the current displays.
struct WindowPositionStore {
    static let originXKey = "floatingAssistant.window.origin.x"
    static let originYKey = "floatingAssistant.window.origin.y"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func save(origin: CGPoint) {
        defaults.set(Double(origin.x), forKey: Self.originXKey)
        defaults.set(Double(origin.y), forKey: Self.originYKey)
    }

    func loadOrigin() -> CGPoint? {
        guard defaults.object(forKey: Self.originXKey) != nil,
              defaults.object(forKey: Self.originYKey) != nil else {
            return nil
        }

        return CGPoint(
            x: defaults.double(forKey: Self.originXKey),
            y: defaults.double(forKey: Self.originYKey)
        )
    }

    func clear() {
        defaults.removeObject(forKey: Self.originXKey)
        defaults.removeObject(forKey: Self.originYKey)
    }

    /// Places the window near the right edge of the primary display, vertically centered.
    static func defaultOrigin(
        windowSize: CGSize,
        screenFrame: CGRect,
        margin: CGFloat = WindowMetrics.screenMargin
    ) -> CGPoint {
        CGPoint(
            x: screenFrame.maxX - windowSize.width - margin,
            y: screenFrame.midY - (windowSize.height / 2)
        )
    }

    /// Keeps at least `minimumVisibleLength` points of the window on some display.
    static func clampedOrigin(
        origin: CGPoint,
        windowSize: CGSize,
        screenFrames: [CGRect],
        minimumVisibleLength: CGFloat = WindowMetrics.minimumVisibleLength
    ) -> CGPoint {
        guard !screenFrames.isEmpty else { return origin }

        let windowRect = CGRect(origin: origin, size: windowSize)
        if screenFrames.contains(where: { isSufficientlyVisible(windowRect, on: $0, minimumVisibleLength: minimumVisibleLength) }) {
            return origin
        }

        let fallbackScreen = screenFrames.max { lhs, rhs in
            intersectionArea(windowRect, lhs) < intersectionArea(windowRect, rhs)
        } ?? screenFrames[0]

        return clampedOrigin(origin, windowSize: windowSize, to: fallbackScreen, minimumVisibleLength: minimumVisibleLength)
    }

    static func isSufficientlyVisible(
        _ windowRect: CGRect,
        on screenFrame: CGRect,
        minimumVisibleLength: CGFloat
    ) -> Bool {
        let visible = windowRect.intersection(screenFrame)
        guard !visible.isNull, !visible.isEmpty else { return false }
        return visible.width >= minimumVisibleLength && visible.height >= minimumVisibleLength
    }

    private static func clampedOrigin(
        _ origin: CGPoint,
        windowSize: CGSize,
        to screenFrame: CGRect,
        minimumVisibleLength: CGFloat
    ) -> CGPoint {
        let minX = screenFrame.minX - windowSize.width + minimumVisibleLength
        let maxX = screenFrame.maxX - minimumVisibleLength
        let minY = screenFrame.minY - windowSize.height + minimumVisibleLength
        let maxY = screenFrame.maxY - minimumVisibleLength

        return CGPoint(
            x: min(max(origin.x, minX), maxX),
            y: min(max(origin.y, minY), maxY)
        )
    }

    private static func intersectionArea(_ rect: CGRect, _ screenFrame: CGRect) -> CGFloat {
        let intersection = rect.intersection(screenFrame)
        guard !intersection.isNull, !intersection.isEmpty else { return 0 }
        return intersection.width * intersection.height
    }
}
