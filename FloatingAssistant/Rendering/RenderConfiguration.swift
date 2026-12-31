import Combine
import Foundation

/// Live visualization parameters consumed by the Metal renderer.
@MainActor
final class RenderConfiguration: ObservableObject {
    @Published var preset: VisualizationPreset = .holographic
    @Published var particleCount: Int = ParticleGenerator.holographicParticleCount
    @Published var particleSize: Float = 1.0
    @Published var coreIntensity: Float = 1.0
    @Published var glowIntensity: Float = 0.22
    @Published var hazeIntensity: Float = 0.55
    @Published var filamentIntensity: Float = 1.05
    @Published var filamentWidth: Float = 0.055
    @Published var orbRadius: Float = 75
    @Published var rotationSpeed: Float = 0.14
    @Published var rotationMultiplier: Float = 1.0
    @Published var breathingMultiplier: Float = 1.0
    @Published var streamOpacity: Float = 0.30
    @Published var turbulence: Float = 0.18
    @Published var outerParticleDensity: Float = 0.92
    @Published var overallOpacity: Float = 0.94
    @Published var isPaused: Bool = false
    @Published var renderingSurfaceSize = WindowMetrics.renderingSurfaceSize
    @Published var articulation: Float = 0.85
    @Published var smile: Float = 0
    @Published var autoBlink: Bool = true
    @Published var lightContrast: Bool = false

    var particleCountRange: ClosedRange<Int> {
        switch preset {
        case .holographic: return ParticleGenerator.holographicParticleCount...ParticleGenerator.holographicParticleCount
        case .plasma: return 4000...25000
        }
    }

    func applyPreset(_ preset: VisualizationPreset) {
        self.preset = preset
        switch preset {
        case .holographic:
            particleCount = ParticleGenerator.holographicParticleCount
            particleSize = 1.0
            coreIntensity = 1.0
            glowIntensity = 0.22
            orbRadius = 75
            rotationMultiplier = 1.0
            breathingMultiplier = 1.0
            streamOpacity = 0.30
            overallOpacity = 0.94
        case .plasma:
            particleCount = 18000
            particleSize = 2.35
            coreIntensity = 0.38
            glowIntensity = 0.82
            hazeIntensity = 0.55
            filamentIntensity = 1.05
            filamentWidth = 0.055
            orbRadius = 75
            rotationSpeed = 0.14
            turbulence = 0.18
            outerParticleDensity = 0.92
            overallOpacity = 0.94
        }
    }
}
