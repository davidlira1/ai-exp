import Combine
import Foundation

/// Owns the independent morph, expression, speech, and assistant-state controllers.
@MainActor
final class VisualizationSession: ObservableObject {
    let configuration: RenderConfiguration
    let shape = ShapeTransitionController()
    let expression = FacialExpressionController()
    let speech = SpeechAnimationController()
    let assistant = AssistantStateController()

    @Published var headYawDegrees: Float = 0

    init(configuration: RenderConfiguration) {
        self.configuration = configuration
    }

    func formOrb() {
        configuration.isPaused = false
        shape.formOrb()
    }

    func formFace() {
        configuration.isPaused = false
        shape.formFace()
    }

    func toggleShape() {
        shape.toggle()
    }

    func speakSample() {
        shape.formFace()
        speech.playSample()
        assistant.setActivity(.speaking)
        configuration.isPaused = false
    }

    func speakSilentPreview() {
        shape.formFace()
        speech.playSilentPreview()
        assistant.setActivity(.speaking)
        configuration.isPaused = false
    }

    func stopSpeech() {
        speech.stop()
        assistant.setActivity(.idle)
    }

    func update(time: Float, deltaTime: Float) {
        if configuration.isPaused {
            speech.setPaused(true)
            return
        }
        speech.setPaused(false)
        shape.update(deltaTime: deltaTime)
        expression.smileTarget = configuration.smile
        expression.autoBlinkEnabled = configuration.autoBlink
        expression.update(time: time, deltaTime: deltaTime)
        speech.articulation = configuration.articulation
        speech.update(deltaTime: deltaTime)
        if speech.isSpeaking {
            assistant.setActivity(.speaking)
        } else if assistant.activity == .speaking {
            assistant.setActivity(.idle)
        }
    }

    var faceYawRadians: Float {
        headYawDegrees * .pi / 180
    }
}
