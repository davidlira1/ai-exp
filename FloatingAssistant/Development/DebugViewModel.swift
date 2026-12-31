import Combine
import Foundation

@MainActor
final class DebugViewModel: ObservableObject {
    let configuration: RenderConfiguration
    let session: VisualizationSession
    @Published var fps: Double = 0
    @Published var particleCountDisplay: Int = ParticleGenerator.holographicParticleCount
    @Published var speechStatus: String = "READY"
    @Published var shapeStatus: String = "ORB"

    private var timer: Timer?
    private weak var renderer: ParticleRenderer?

    init(configuration: RenderConfiguration, renderer: ParticleRenderer?, session: VisualizationSession) {
        self.configuration = configuration
        self.renderer = renderer
        self.session = session
        self.particleCountDisplay = configuration.particleCount
    }

    func start() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
            }
        }
        refresh()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func refresh() {
        fps = renderer?.currentFPS ?? 0
        particleCountDisplay = configuration.particleCount
        speechStatus = session.speech.statusText
        if session.shape.isOrb {
            shapeStatus = "ORB"
        } else if session.shape.isFace {
            shapeStatus = session.speech.isSpeaking ? "SPEAKING" : "FACE"
        } else {
            shapeStatus = "TRANSFORMING"
        }
    }
}
