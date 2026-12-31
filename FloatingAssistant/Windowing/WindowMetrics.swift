import CoreGraphics
import Foundation

/// Shared window and visualization dimensions.
/// The rendering surface is intentionally larger than the orb so glow,
/// particle drift, and later shape changes have room to draw.
enum WindowMetrics {
    static let orbDiameter: CGFloat = 150
    /// Larger than the idle orb so the holographic face can form without clipping.
    static let renderingSurfaceSize = CGSize(width: 360, height: 400)
    static let screenMargin: CGFloat = 36
    static let minimumVisibleLength: CGFloat = 48
    static let dragThreshold: CGFloat = 4
}
