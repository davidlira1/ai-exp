import AVFoundation
import Foundation

enum SpeechPlaybackMode {
    case manual
    case audio
    case silent
}

/// Timed viseme playback for the included speech sample. Independent of morph progress.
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
    private var lastPoseTarget: FacePose = .rest

    override init() {
        super.init()
        if let url = Bundle.main.url(forResource: "voice-sample", withExtension: "wav") {
            player = try? AVAudioPlayer(contentsOf: url)
            player?.delegate = self
            player?.prepareToPlay()
        }
    }

    var isSpeaking: Bool { mode != .manual }

    func playSample() {
        start(mode: .audio)
    }

    func playSilentPreview() {
        start(mode: .silent)
    }

    func stop() {
        resetSpeech()
    }

    func setManualViseme(_ name: String) {
        resetSpeech()
        manualViseme = name
        currentViseme = name
    }

    func setPaused(_ paused: Bool) {
        guard mode == .audio else { return }
        if paused {
            player?.pause()
        } else {
            player?.play()
        }
    }

    func update(deltaTime: Float) {
        var target = FaceRig.viseme(named: manualViseme)
        currentPhone = "—"
        currentViseme = manualViseme

        if mode != .manual {
            if mode == .audio, let player {
                speechTime = Float(player.currentTime)
                if !player.isPlaying && speechTime > 0.01 && speechTime >= SpeechSample.duration - 0.02 {
                    resetSpeech()
                    target = .rest
                }
            } else {
                speechTime += deltaTime
            }

            if mode != .manual {
                if speechTime >= SpeechSample.duration {
                    resetSpeech()
                    target = .rest
                } else {
                    let sample = FaceRig.sample(segments: SpeechSample.segments, time: speechTime)
                    target = sample.pose
                    currentPhone = sample.phone
                    currentViseme = sample.viseme
                }
            }
        }

        lastPoseTarget = target
        pose = FaceRig.advance(current: pose, destination: target, dt: deltaTime, intensity: articulation)
        refreshStatus()
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            if self.mode == .audio {
                self.resetSpeech()
            }
        }
    }

    private func start(mode: SpeechPlaybackMode) {
        resetSpeech()
        self.mode = mode
        speechTime = 0
        if mode == .audio {
            player?.currentTime = 0
            let started = player?.play() ?? false
            if !started {
                self.mode = .silent
                statusText = "AUDIO UNAVAILABLE · SILENT PREVIEW"
            }
        }
        refreshStatus()
    }

    private func resetSpeech() {
        mode = .manual
        speechTime = 0
        manualViseme = "REST"
        currentViseme = "REST"
        currentPhone = "—"
        player?.stop()
        player?.currentTime = 0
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
