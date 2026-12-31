import Foundation

/// Blink and smile, independent of speech visemes and shape morphing.
@MainActor
final class FacialExpressionController {
    var autoBlinkEnabled = true
    var smileTarget: Float = 0
    private(set) var smile: Float = 0
    private(set) var blink: Float = 0

    private var blinkStart: Float = -1
    private var nextBlink: Float = 2.3
    private var blinkSeed: Int64 = 1441
    private var blinkRequested = false

    func triggerBlink() {
        blinkRequested = true
    }

    func update(time: Float, deltaTime: Float) {
        if blinkRequested {
            blinkStart = time
            nextBlink = time + blinkDelay()
            blinkRequested = false
        } else if autoBlinkEnabled && time >= nextBlink && time - blinkStart > 0.255 {
            blinkStart = time
            nextBlink = time + blinkDelay()
        }
        blink = FaceRig.blinkEnvelope(time - blinkStart)
        smile += (smileTarget - smile) * (1 - exp(-deltaTime * 10))
    }

    private func blinkDelay() -> Float {
        blinkSeed = (blinkSeed * 16807) % 2_147_483_647
        return 2.1 + 3.8 * (Float(blinkSeed) / 2_147_483_647)
    }
}
