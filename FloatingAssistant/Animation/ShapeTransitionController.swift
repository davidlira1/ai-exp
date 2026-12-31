import Foundation

/// Critically damped orb ↔ face morph. Independent of speech and expression.
@MainActor
final class ShapeTransitionController {
    private(set) var amount: Float = 0
    private(set) var velocity: Float = 0
    private(set) var target: Float = 0

    var smoothedAmount: Float {
        let x = min(max(amount, 0), 1)
        return x * x * (3 - 2 * x)
    }

    var isOrb: Bool { amount < 0.015 }
    var isFace: Bool { amount > 0.985 }

    func formOrb() {
        target = 0
    }

    func formFace() {
        target = 1
    }

    func toggle() {
        if target >= 0.5 {
            formOrb()
        } else {
            formFace()
        }
    }

    func scrub(to value: Float) {
        amount = min(max(value, 0), 1)
        target = amount
        velocity = 0
    }

    func update(deltaTime: Float) {
        let step: Float = 0.016
        var remaining = deltaTime
        while remaining > 0 {
            let h = min(step, remaining)
            velocity += (12.25 * (target - amount) - 7 * velocity) * h
            amount += velocity * h
            remaining -= h
        }
        if amount < 0 {
            amount = 0
            velocity = max(0, velocity)
        }
        if amount > 1 {
            amount = 1
            velocity = min(0, velocity)
        }
        if abs(target - amount) < 0.0005 && abs(velocity) < 0.001 {
            amount = target
            velocity = 0
        }
    }
}
