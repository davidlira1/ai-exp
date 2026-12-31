import SwiftUI

/// Temporary Milestone 1 stand-in for the Metal particle sphere.
struct PlaceholderOrbView: View {
    var diameter: CGFloat = WindowMetrics.orbDiameter

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color.white.opacity(0.95),
                            Color(red: 0.45, green: 0.86, blue: 0.98).opacity(0.92),
                            Color(red: 0.12, green: 0.42, blue: 0.86).opacity(0.78)
                        ],
                        center: .center,
                        startRadius: 2,
                        endRadius: diameter / 2
                    )
                )
                .frame(width: diameter, height: diameter)
                .shadow(color: Color(red: 0.25, green: 0.72, blue: 0.95).opacity(0.55), radius: 18)
                .shadow(color: Color.white.opacity(0.28), radius: 6)
        }
        .frame(width: WindowMetrics.renderingSurfaceSize.width, height: WindowMetrics.renderingSurfaceSize.height)
        .background(Color.clear)
        .allowsHitTesting(false)
    }
}

#Preview {
    PlaceholderOrbView()
        .padding(24)
        .background(Color.black.opacity(0.35))
}
