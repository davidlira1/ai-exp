import AVFoundation
import Foundation

enum SpeechPlaybackMode {
    case manual
    case audio
    case silent
}

/// Audio-clock-driven visemes, independent of the orb/face morph.
@MainActor
final class SpeechAnimationController: NSObject, AVAudioPlayerDelegate {
    var articulation: Float = 0.85
    var manualViseme: String = "REST"

    private(set) var mode: SpeechPlaybackMode = .manual
    private(set) var speechTime: Float = 0
    private(set) var pose: FacePose = .rest
    private(set) var currentPhone: String = "—"
    private(set) var currentViseme: String = "REST"
    private(set) var statusText: String = "READY"

    private var player: AVAudioPlayer?
    private var segments = SpeechSample.segments
    private var duration = SpeechSample.duration
    private var paused = false

    var isSpeaking: Bool { mode != .manual }

    func playGenerated(_ pack: KokoroSpeechPack) throws {
        resetSpeech()
        let generatedPlayer = try AVAudioPlayer(data: pack.audioBase64)
        guard abs(generatedPlayer.duration - pack.duration) <= 0.025 else {
            throw KokoroSpeechError.invalidResponse
        }
        segments = pack.segments
        duration = Float(pack.duration)
        try startAudio(generatedPlayer)
    }

    // Kept for the existing deterministic renderer demo / regression sample.
    func playSample() {
        resetSpeech()
        segments = SpeechSample.segments
        duration = SpeechSample.duration
        do {
            if let url = Bundle.main.url(forResource: "voice-sample", withExtension: "wav") {
                try startAudio(AVAudioPlayer(contentsOf: url))
                return
            }
        } catch {
            // Retain the deterministic silent regression preview.
        }
        playSilentPreview()
    }

    func playSilentPreview() {
        resetSpeech()
        segments = SpeechSample.segments
        duration = SpeechSample.duration
        mode = .silent
        refreshStatus()
    }

    func stop() { resetSpeech() }

    func setManualViseme(_ name: String) {
        resetSpeech()
        manualViseme = name
        currentViseme = name
    }

    func setPaused(_ paused: Bool) {
        guard mode == .audio, self.paused != paused else { return }
        self.paused = paused
        if paused {
            player?.pause()
        } else if player?.play() != true {
            resetSpeech()
        }
    }

    func update(deltaTime: Float) {
        var target = FaceRig.viseme(named: manualViseme)
        currentPhone = "—"
        currentViseme = manualViseme
        if mode != .manual {
            if mode == .audio, let player {
                speechTime = Float(player.currentTime)
            } else {
                speechTime += deltaTime
            }
            if speechTime >= duration {
                resetSpeech()
                target = .rest
            } else {
                let sample = FaceRig.sample(segments: segments, time: speechTime)
                target = sample.pose
                currentPhone = sample.phone
                currentViseme = sample.viseme
            }
        }

        pose = FaceRig.advance(current: pose, destination: target, dt: deltaTime, intensity: articulation)
        refreshStatus()
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let finishedID = ObjectIdentifier(player)
        Task { @MainActor [weak self] in
            // Ignore an old player's delegate callback after starting new speech.
            guard let self, let activePlayer = self.player,
                  ObjectIdentifier(activePlayer) == finishedID else { return }
            self.resetSpeech()
        }
    }

    private func startAudio(_ audioPlayer: AVAudioPlayer) throws {
        player = audioPlayer
        audioPlayer.delegate = self
        audioPlayer.prepareToPlay()
        guard audioPlayer.play() else {
            resetSpeech()
            throw KokoroSpeechError.audioPlayback
        }
        mode = .audio
        refreshStatus()
    }

    private func resetSpeech() {
        mode = .manual
        speechTime = 0
        manualViseme = "REST"
        currentViseme = "REST"
        currentPhone = "—"
        paused = false
        player?.delegate = nil
        player?.stop()
        player = nil
        refreshStatus()
    }

    private func refreshStatus() {
        switch mode {
        case .manual:
            statusText = "READY"
        case .audio:
            statusText = String(format: "SPEAKING %.2f s", speechTime)
        case .silent:
            statusText = String(format: "SILENT %.2f s", speechTime)
        }
    }
}
