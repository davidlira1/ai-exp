import Foundation
import simd

struct FacePose: Equatable {
    var jaw: Float
    var open: Float
    var spread: Float
    var round: Float
    var teeth: Float

    static let rest = FacePose(jaw: 0, open: 0, spread: 0, round: 0, teeth: 0)
}

struct FaceWeights {
    var x: Float
    var y: Float
    var z: Float
    var luma: Float
    var mouth: Float
    var arch: Float
    var lipFall: Float
    var lipY: Float
    var lipDistance: Float
    var lowerMix: Float
    var jawRegion: Float
    var smileRegion: Float
    var eyeMask: Float
    var lidSeam: Float
    var insideEye: Float
    var cheek: Float
    var cheekPull: Float
}

struct FaceReserve {
    enum Kind: Float {
        case tooth = 1
        case lid = 2
    }

    var kind: Kind
    var x: Float
    var y: Float
    var row: Float
    var phase: Float
    var side: Float
}

struct FaceSample {
    var phone: String
    var viseme: String
    var pose: FacePose
}

enum FaceRig {
    static let visemes: [String: FacePose] = [
        "REST": FacePose(jaw: 0, open: 0, spread: 0, round: 0, teeth: 0),
        "MBP": FacePose(jaw: 0.02, open: 0, spread: 0.02, round: 0.10, teeth: 0),
        "AA": FacePose(jaw: 0.83, open: 0.88, spread: 0.10, round: 0, teeth: 0.36),
        "EH": FacePose(jaw: 0.52, open: 0.55, spread: 0.36, round: 0, teeth: 0.62),
        "EE": FacePose(jaw: 0.22, open: 0.24, spread: 0.70, round: 0, teeth: 0.95),
        "OH": FacePose(jaw: 0.58, open: 0.68, spread: 0, round: 0.72, teeth: 0.04),
        "OO": FacePose(jaw: 0.26, open: 0.40, spread: 0, round: 0.95, teeth: 0.02),
        "FV": FacePose(jaw: 0.10, open: 0.12, spread: 0.20, round: 0, teeth: 0.85),
        "TH": FacePose(jaw: 0.28, open: 0.32, spread: 0.24, round: 0, teeth: 0.60),
        "CH": FacePose(jaw: 0.28, open: 0.34, spread: 0, round: 0.47, teeth: 0.55),
        "L": FacePose(jaw: 0.43, open: 0.42, spread: 0.14, round: 0, teeth: 0.65),
        "R": FacePose(jaw: 0.20, open: 0.25, spread: 0, round: 0.31, teeth: 0.25),
        "SZ": FacePose(jaw: 0.12, open: 0.14, spread: 0.40, round: 0, teeth: 0.82)
    ]

    static let phones: [String: String] = [
        "pau": "REST", "sil": "REST", "b": "MBP", "m": "MBP", "p": "MBP",
        "aa": "AA", "ae": "AA", "ah": "AA", "ax": "EH", "hh": "EH", "ay": "AA", "aw": "OH",
        "eh": "EH", "ey": "EH", "ih": "EE", "iy": "EE", "y": "EE", "ow": "OH", "ao": "OH",
        "uw": "OO", "uh": "OO", "w": "OO", "oy": "OH",
        "f": "FV", "v": "FV", "th": "TH", "dh": "TH", "ch": "CH", "jh": "CH", "sh": "CH", "zh": "CH",
        "l": "L", "r": "R", "er": "R", "s": "SZ", "z": "SZ", "t": "TH", "d": "TH", "n": "TH",
        "ng": "EH", "k": "EH", "g": "EH"
    ]

    static let diphthongs: [String: (String, String)] = [
        "ay": ("AA", "EE"),
        "aw": ("AA", "OO"),
        "ow": ("OH", "OO"),
        "ey": ("EH", "EE"),
        "oy": ("OH", "EE")
    ]

    static func viseme(named name: String) -> FacePose {
        visemes[name] ?? .rest
    }

    static func blend(_ a: FacePose, _ b: FacePose, _ t: Float) -> FacePose {
        FacePose(
            jaw: mix(a.jaw, b.jaw, t),
            open: mix(a.open, b.open, t),
            spread: mix(a.spread, b.spread, t),
            round: mix(a.round, b.round, t),
            teeth: mix(a.teeth, b.teeth, t)
        )
    }

    static func advance(current: FacePose, destination: FacePose, dt: Float, intensity: Float) -> FacePose {
        let scaled = FacePose(
            jaw: saturate(destination.jaw * intensity),
            open: saturate(destination.open * intensity),
            spread: saturate(destination.spread * intensity),
            round: saturate(destination.round * intensity),
            teeth: 0
        )
        func step(_ current: Float, _ target: Float, rate: Float) -> Float {
            mix(current, target, 1 - exp(-max(0, dt) * rate))
        }
        return FacePose(
            jaw: step(current.jaw, scaled.jaw, rate: 12),
            open: step(current.open, scaled.open, rate: scaled.open < current.open ? 24 : 16),
            spread: step(current.spread, scaled.spread, rate: 14),
            round: step(current.round, scaled.round, rate: 14),
            teeth: step(current.teeth, scaled.teeth, rate: 14)
        )
    }

    static func phonePose(_ phone: String, phase: Float = 0.5) -> FacePose {
        if let pair = diphthongs[phone] {
            return blend(viseme(named: pair.0), viseme(named: pair.1), smooth((phase - 0.15) / 0.72))
        }
        return viseme(named: phones[phone] ?? "EH")
    }

    static func sample(segments: [SpeechSegment], time: Float) -> FaceSample {
        guard let last = segments.last, time >= 0, time < last.end else {
            return FaceSample(phone: "pau", viseme: "REST", pose: .rest)
        }
        guard let index = segments.firstIndex(where: { time >= $0.start && time < $0.end }) else {
            return FaceSample(phone: "pau", viseme: "REST", pose: .rest)
        }

        let segment = segments[index]
        let previous = index > 0 ? segments[index - 1] : nil
        let next = index + 1 < segments.count ? segments[index + 1] : nil
        let duration = segment.end - segment.start
        let edge = min(0.075, duration * 0.44)
        var pose = phonePose(segment.phone, phase: (time - segment.start) / duration)

        if let previous, time - segment.start < edge {
            let boundary = blend(phonePose(previous.phone, phase: 1), phonePose(segment.phone, phase: 0), 0.5)
            pose = blend(boundary, pose, smooth((time - segment.start) / edge))
        }
        if let next, segment.end - time < edge {
            let boundary = blend(phonePose(segment.phone, phase: 1), phonePose(next.phone, phase: 0), 0.5)
            pose = blend(pose, boundary, 1 - smooth((segment.end - time) / edge))
        }

        return FaceSample(
            phone: segment.phone,
            viseme: phones[segment.phone] ?? "EH",
            pose: pose
        )
    }

    static func blinkEnvelope(_ t: Float) -> Float {
        if t < 0 || t >= 0.255 { return 0 }
        if t < 0.075 { return smooth(t / 0.075) }
        if t < 0.105 { return 1 }
        return 1 - smooth((t - 0.105) / 0.15)
    }

    static func weights(for target: SIMD4<Float>) -> FaceWeights {
        let x = target.x
        let y = target.y
        let mouthY: Float = 0.313
        let mouthHalf: Float = 0.195
        let eyeY: Float = -0.158
        let eyeLeft: Float = -0.226
        let eyeRight: Float = 0.232
        let lipY = mouthY - 0.014 * pow(clamp(abs(x) / mouthHalf, 0, 1), 1.6)
        let mouth = gaussian(x, 0.26) * gaussian(y - lipY, 0.112)
        let arch = pow(max(0, cos(Float.pi * 0.5 * clamp(abs(x) / mouthHalf, 0, 1))), 1.65)
        let lipFall = gaussian(y - lipY, 0.078)
        let lipDistance = y - lipY
        let lowerMix = smooth((lipDistance + 0.012) / 0.024)
        let jawRegion = smooth((y - mouthY + 0.025) / 0.14) * (1 - smooth((y - 0.60) / 0.30)) * (1 - smooth((abs(x) - 0.24) / 0.25))
        let cheekPull = gaussian(abs(x) - 0.25, 0.105) * gaussian(y - 0.27, 0.115)
        let smileRegion = gaussian(y - lipY, 0.12) * gaussian(x, 0.31) * pow(min(1, abs(x) / mouthHalf), 1.6)
        let eyeX = x < 0 ? eyeLeft : eyeRight
        let ex = x - eyeX
        let ey = y - eyeY
        let eyeMask = (1 - smooth((abs(ex) - 0.078) / 0.043)) * (1 - smooth((abs(ey) - 0.038) / 0.050))
        let lidSeam = eyeY + 0.009 + 0.012 * pow(ex / 0.11, 2)
        let eyeOpening = pow(ex / 0.112, 2) + pow(ey / 0.052, 2)
        let insideEye = 1 - smooth((eyeOpening - 0.70) / 0.40)
        let cheek = gaussian(abs(x) - 0.31, 0.15) * gaussian(y - 0.13, 0.15)
        return FaceWeights(
            x: x, y: y, z: target.z, luma: target.w,
            mouth: mouth, arch: arch, lipFall: lipFall, lipY: lipY,
            lipDistance: lipDistance, lowerMix: lowerMix, jawRegion: jawRegion,
            smileRegion: smileRegion, eyeMask: eyeMask, lidSeam: lidSeam,
            insideEye: insideEye, cheek: cheek, cheekPull: cheekPull
        )
    }

    static func reserves() -> [FaceReserve] {
        var list: [FaceReserve] = []
        for j in 0..<3 {
            for i in 0..<30 {
                let x = -0.145 + (0.29 / 29) * Float(i)
                list.append(
                    FaceReserve(
                        kind: .tooth,
                        x: x,
                        y: 0,
                        row: Float(j) / 2,
                        phase: Float((i * 19 + j * 7) % 31) / 31,
                        side: 0
                    )
                )
            }
        }
        for side: Float in [-1, 1] {
            for i in 0..<132 {
                let u = (Float(i) + 0.5) / 132
                let angle = Float(i) * 2.399963
                let r = sqrt(u)
                let eyeX: Float = side < 0 ? -0.226 : 0.232
                list.append(
                    FaceReserve(
                        kind: .lid,
                        x: eyeX + r * 0.103 * cos(angle),
                        y: -0.158 + r * 0.047 * sin(angle),
                        row: 0,
                        phase: Float(i % 23) / 23,
                        side: side
                    )
                )
            }
        }
        return list
    }

    static func deformedVertex(weights: FaceWeights, pose: FacePose, blink: Float, smile: Float) -> (position: SIMD3<Float>, alpha: Float, iris: Float) {
        let width = 1 + 0.20 * pose.spread - 0.42 * pose.round
        let smileLift = 0.030 * smile * weights.smileRegion + 0.008 * smile * weights.cheek
        let opening = pose.open * weights.arch
        let lipDelta = mix(-0.012, 0.063, weights.lowerMix) * opening * weights.lipFall
        let jawDelta = 0.023 * pose.jaw * weights.jawRegion
        let x = weights.x * (1 + (width - 1) * weights.mouth) + sign(weights.x) * 0.006 * (pose.spread - pose.round) * weights.cheekPull
        var y = weights.y + lipDelta + jawDelta - smileLift - 0.004 * pose.spread * weights.cheekPull
        let z = weights.z + 0.027 * pose.round * weights.mouth - 0.015 * pose.jaw * weights.jawRegion
        let gapTop = weights.lipY - 0.012 * opening - smileLift
        let gapBottom = weights.lipY + 0.063 * opening + 0.004 * pose.jaw * weights.arch - smileLift
        let inside = min(y - gapTop, gapBottom - y)
        let aperture = 1 - smooth(inside / 0.013) * smooth((pose.open - 0.07) / 0.15) * smooth(weights.arch / 0.20)
        y = mix(y, weights.lidSeam, blink * weights.eyeMask * 0.88)
        let alpha = aperture * (1 - 0.92 * blink * weights.insideEye) * (1 - 0.42 * blink * weights.eyeMask)
        return (SIMD3(x, y, z), alpha, 1 - blink * weights.eyeMask)
    }

    private static func mix(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
    private static func clamp(_ v: Float, _ a: Float, _ b: Float) -> Float { min(max(v, a), b) }
    private static func saturate(_ v: Float) -> Float { clamp(v, 0, 1) }
    private static func smooth(_ v: Float) -> Float {
        let x = saturate(v)
        return x * x * (3 - 2 * x)
    }
    private static func gaussian(_ x: Float, _ s: Float) -> Float { exp(-((x / s) * (x / s))) }
    private static func sign(_ v: Float) -> Float { v < 0 ? -1 : (v > 0 ? 1 : 0) }
}
