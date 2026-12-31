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
    @Published var speechText = SpeechSample.text
    @Published var speechVoice: KokoroVoice = .bella
    @Published private(set) var isGeneratingSpeech = false
    @Published private(set) var speechMessage: String?

    private let kokoro = KokoroSpeechEngine()
    private var activeSpeechRequest: UUID?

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

    func speakText() {
        let text = speechText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isGeneratingSpeech, !text.isEmpty, text.count <= 1000 else { return }
        let voice = speechVoice
        let requestID = UUID()
        activeSpeechRequest = requestID
        isGeneratingSpeech = true
        speechMessage = "Generating with Kokoro · " + voice.title + "…"
        speech.stop()
        formFace()
        assistant.setActivity(.thinking)
        let engine = kokoro
        Task { @MainActor [weak self] in
            do {
                let pack = try await engine.synthesize(text: text, voice: voice)
                guard let self else { return }
                self.isGeneratingSpeech = false
                guard self.activeSpeechRequest == requestID else {
                    self.speechMessage = nil
                    return
                }
                try self.speech.playGenerated(pack)
                self.activeSpeechRequest = nil
                self.speechMessage = "Kokoro · " + voice.title
                self.configuration.isPaused = false
                self.assistant.setActivity(.speaking)
            } catch {
                guard let self else { return }
                self.isGeneratingSpeech = false
                // Playback errors occur after the synthesis request has been
                // accepted; cancellation, in contrast, ignores the late result.
                if self.activeSpeechRequest == requestID {
                    self.activeSpeechRequest = nil
                    self.speechMessage = error.localizedDescription
                    self.assistant.setActivity(.idle)
                } else {
                    self.speechMessage = nil
                }
            }
        }
    }

    func speakSample() {
        stopSpeech()
        shape.formFace()
        speech.playSample()
        assistant.setActivity(.speaking)
        configuration.isPaused = false
    }

    func speakSilentPreview() {
        stopSpeech()
        shape.formFace()
        speech.playSilentPreview()
        assistant.setActivity(.speaking)
        configuration.isPaused = false
    }

    func stopSpeech() {
        activeSpeechRequest = nil
        speech.stop()
        speechMessage = isGeneratingSpeech ? "Cancelled · waiting for local worker to finish" : nil
        assistant.setActivity(.idle)
    }

    func shutdownSpeechEngine() {
        stopSpeech()
        kokoro.shutdown()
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
