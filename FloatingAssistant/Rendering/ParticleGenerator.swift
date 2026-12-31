import Foundation
import simd

struct HolographicParticleSet {
    var particles: [Particle]
    var faces: [FaceAttributes]
}

enum ParticleGenerator {
    static let holographicPrimaryCount = 650
    static let holographicFaceTargetCount = 10_067
    static let holographicReserveCount = 354
    static let holographicParticleCount = holographicFaceTargetCount + holographicReserveCount

    static func makeParticles(count: Int, preset: VisualizationPreset = .holographic) -> [Particle] {
        switch preset {
        case .holographic:
            return makeHolographicSet(count: count).particles
        case .plasma:
            return makePlasmaParticles(count: count)
        }
    }

    /// Reproduces the HTML reference generator: 650 stable spherical particles.
    static func makeHolographicParticles(count: Int) -> [Particle] {
        makeHolographicSet(count: count).particles
    }

    static func makeHolographicSet(count: Int = holographicParticleCount) -> HolographicParticleSet {
        var targets = FaceTargetStore.loadTargets()
        var shuffleRNG = HTMLReferenceGenerator(seed: 78)
        if targets.count > 1 {
            for index in stride(from: targets.count - 1, through: 1, by: -1) {
                let swapIndex = Int(shuffleRNG.nextFloat() * Float(index + 1))
                targets.swapAt(index, min(swapIndex, index))
            }
        }

        let reserves = FaceRig.reserves()
        let total = holographicParticleCount
        let clamped = min(max(count, 1), total)
        var rng = HTMLReferenceGenerator(seed: 78)
        var particles: [Particle] = []
        var faces: [FaceAttributes] = []
        particles.reserveCapacity(clamped)
        faces.reserveCapacity(clamped)

        for index in 0..<clamped {
            let azimuth = rng.nextFloat() * Float.pi * 2
            let z = rng.nextFloat() * 2 - 1
            let sizeSeed = rng.nextFloat()
            let colorSeed = rng.nextFloat()
            let ring = sqrt(max(0, 1 - z * z))
            // Store Y flipped so rest/morph targets match HTML canvas orientation.
            let rest = SIMD3(cos(azimuth) * ring, -z, sin(azimuth) * ring)

            var particle = Particle()
            particle.positionSize = SIMD4(rest.x, rest.y, rest.z, 0.6 + sizeSeed * 1.7)
            particle.velocityBrightness = SIMD4(0, 0, 0, 1)
            particle.restSeed = SIMD4(rest.x, rest.y, rest.z, sizeSeed)
            particle.color = holographicColor(colorSeed)
            particle.orbit = SIMD4(azimuth, z, sizeSeed, colorSeed)
            particle.meta = SIMD4(Float(ParticlePopulationMain), Float(index), sizeSeed, index < holographicPrimaryCount ? 1 : 0)
            particles.append(particle)

            if index < targets.count {
                faces.append(faceAttributes(for: targets[index]))
            } else {
                faces.append(reserveAttributes(reserves[index - targets.count]))
            }
        }

        return HolographicParticleSet(particles: particles, faces: faces)
    }

    private static func faceAttributes(for target: SIMD4<Float>) -> FaceAttributes {
        let weights = FaceRig.weights(for: target)
        var attributes = FaceAttributes()
        attributes.target = target
        attributes.weights0 = SIMD4(weights.mouth, weights.arch, weights.lipFall, weights.lipY)
        attributes.weights1 = SIMD4(weights.lipDistance, weights.lowerMix, weights.jawRegion, weights.smileRegion)
        attributes.weights2 = SIMD4(weights.eyeMask, weights.lidSeam, weights.insideEye, weights.cheek)
        attributes.weights3 = SIMD4(weights.cheekPull, 0, 0, 0)
        return attributes
    }

    private static func reserveAttributes(_ reserve: FaceReserve) -> FaceAttributes {
        var attributes = FaceAttributes()
        attributes.target = SIMD4(reserve.x, reserve.y, 0.255, 0.5)
        attributes.weights0 = SIMD4(0, 0, 0, 0)
        attributes.weights1 = SIMD4(0, 0, 0, 0)
        attributes.weights2 = SIMD4(0, 0, 0, 0)
        attributes.weights3 = SIMD4(0, reserve.kind.rawValue, reserve.phase, reserve.side)
        return attributes
    }

    static func makePlasmaParticles(count: Int) -> [Particle] {
        let clamped = max(count, 1)
        var rng = SeededGenerator(seed: 0xC0FFEE)

        let hazeCount = max(Int(Float(clamped) * 0.08), 180)
        let filamentCount = max(Int(Float(clamped) * 0.20), 360)
        let remaining = max(clamped - hazeCount - filamentCount, 4)
        let innerCount = Int(Float(remaining) * 0.14)
        let outerCount = Int(Float(remaining) * 0.14)
        let accentCount = max(Int(Float(remaining) * 0.03), 16)
        let mainCount = max(remaining - innerCount - outerCount - accentCount, 1)

        var particles: [Particle] = []
        particles.reserveCapacity(clamped)

        appendPopulation(count: innerCount, population: ParticlePopulationInner, rng: &rng, into: &particles)
        appendPopulation(count: mainCount, population: ParticlePopulationMain, rng: &rng, into: &particles)
        appendPopulation(count: accentCount, population: ParticlePopulationAccent, rng: &rng, into: &particles)
        appendPopulation(count: outerCount, population: ParticlePopulationOuter, rng: &rng, into: &particles)
        appendPopulation(count: hazeCount, population: ParticlePopulationHaze, rng: &rng, into: &particles)
        appendFilaments(count: filamentCount, rng: &rng, into: &particles)

        if particles.count > clamped {
            particles.removeLast(particles.count - clamped)
        }
        while particles.count < clamped {
            appendPopulation(count: 1, population: ParticlePopulationMain, rng: &rng, into: &particles)
        }

        return particles
    }

    private static func appendPopulation(
        count: Int,
        population: Int,
        rng: inout SeededGenerator,
        into particles: inout [Particle]
    ) {
        for _ in 0..<count {
            let seed = rng.nextFloat()
            let rest = restPosition(for: population, seed: seed, rng: &rng)
            particles.append(
                makeParticle(
                    id: particles.count,
                    population: population,
                    rest: rest,
                    seed: seed,
                    rng: &rng
                )
            )
        }
    }

    private static func appendFilaments(
        count: Int,
        rng: inout SeededGenerator,
        into particles: inout [Particle]
    ) {
        let streamCount = 16
        for offset in 0..<count {
            let stream = offset % streamCount
            let streamSeed = Float(stream) / Float(streamCount)
            let along = Float(offset / streamCount) / Float(max(count / streamCount, 1))
            let arcLength = 1.15 + Float(stream % 5) * 0.28
            let phase = along * arcLength
            var particle = makeParticle(
                id: particles.count,
                population: ParticlePopulationFilament,
                rest: SIMD3<Float>(0, 0, 0),
                seed: streamSeed + rng.nextFloat() * 0.01,
                rng: &rng
            )
            particle.orbit = SIMD4(
                0.62 + Float(stream % 7) * 0.05,
                0.10 + Float(stream) * 0.012,
                phase,
                Float(stream) * 0.41
            )
            particle.positionSize.w = 1.05 + rng.nextFloat() * 0.75
            particle.meta.w = Float(stream)
            particle.restSeed.x = (rng.nextFloat() - 0.5) * 2
            particle.restSeed.y = (rng.nextFloat() - 0.5) * 2
            particle.restSeed.z = (rng.nextFloat() - 0.5) * 2
            particles.append(particle)
        }
    }

    private static func restPosition(for population: Int, seed: Float, rng: inout SeededGenerator) -> SIMD3<Float> {
        let direction = randomDirection(rng: &rng)
        switch population {
        case ParticlePopulationInner:
            let radius = 0.08 + pow(rng.nextFloat(), 0.85) * 0.34
            return direction * radius
        case ParticlePopulationOuter:
            let radius = 0.98 + rng.nextFloat() * 0.42
            return direction * radius
        case ParticlePopulationAccent:
            let radius = 0.28 + rng.nextFloat() * 0.62
            return direction * radius
        case ParticlePopulationHaze:
            let radius = pow(rng.nextFloat(), 0.55) * 0.92
            return direction * radius
        default:
            let volume = rng.nextFloat()
            let radius: Float
            if volume < 0.62 {
                radius = 0.18 + pow(rng.nextFloat(), 0.72) * 0.78
            } else {
                radius = 0.70 + rng.nextFloat() * 0.30
            }
            let clump = 0.94 + 0.10 * sin(direction.x * 7.0 + direction.z * 5.0 + seed * 4.0)
            return direction * (radius * clump)
        }
    }

    private static func makeParticle(
        id: Int,
        population: Int,
        rest: SIMD3<Float>,
        seed: Float,
        rng: inout SeededGenerator
    ) -> Particle {
        var particle = Particle()
        particle.positionSize = SIMD4(rest.x, rest.y, rest.z, sizeMultiplier(for: population, rng: &rng))
        particle.velocityBrightness = SIMD4(0, 0, 0, 1)
        particle.restSeed = SIMD4(rest.x, rest.y, rest.z, seed)
        particle.color = color(for: population, seed: seed, rng: &rng)
        particle.orbit = SIMD4(length(rest), 0.2 + seed * 0.15, seed * Float.pi * 2, seed)
        particle.meta = SIMD4(Float(population), Float(id), 0.35 + seed * 1.1, 0)
        return particle
    }

    private static func sizeMultiplier(for population: Int, rng: inout SeededGenerator) -> Float {
        switch population {
        case ParticlePopulationInner:
            return 0.70 + rng.nextFloat() * 0.55
        case ParticlePopulationOuter:
            return 0.40 + rng.nextFloat() * 0.45
        case ParticlePopulationAccent:
            return 1.45 + rng.nextFloat() * 0.85
        case ParticlePopulationFilament:
            return 0.80 + rng.nextFloat() * 0.55
        case ParticlePopulationHaze:
            return 3.4 + rng.nextFloat() * 2.8
        default:
            let roll = rng.nextFloat()
            if roll < 0.12 {
                return 1.35 + rng.nextFloat() * 0.70
            }
            return 0.55 + rng.nextFloat() * 0.85
        }
    }

    private static func color(for population: Int, seed: Float, rng: inout SeededGenerator) -> SIMD4<Float> {
        let brightness: Float
        let rgb: SIMD3<Float>
        switch population {
        case ParticlePopulationInner:
            brightness = 0.58 + rng.nextFloat() * 0.28
            rgb = mix(SIMD3(0.88, 0.96, 1.0), SIMD3(0.62, 0.90, 1.0), seed)
        case ParticlePopulationOuter:
            brightness = 0.38 + rng.nextFloat() * 0.30
            rgb = mix(SIMD3(0.40, 0.76, 1.0), SIMD3(0.36, 0.88, 0.90), seed)
        case ParticlePopulationAccent:
            brightness = 0.88 + rng.nextFloat() * 0.18
            rgb = mix(SIMD3(0.94, 0.98, 1.0), SIMD3(0.58, 0.90, 1.0), seed)
        case ParticlePopulationFilament:
            brightness = 0.72 + rng.nextFloat() * 0.26
            rgb = mix(SIMD3(0.48, 0.90, 1.0), SIMD3(0.30, 0.96, 0.90), seed)
        case ParticlePopulationHaze:
            brightness = 0.08 + rng.nextFloat() * 0.08
            rgb = mix(SIMD3(0.26, 0.64, 0.94), SIMD3(0.38, 0.80, 0.98), seed)
        default:
            brightness = 0.58 + rng.nextFloat() * 0.36
            let palette = rng.nextFloat()
            if palette < 0.42 {
                rgb = SIMD3(0.32, 0.78, 1.0)
            } else if palette < 0.78 {
                rgb = SIMD3(0.24, 0.88, 0.94)
            } else {
                rgb = SIMD3(0.70, 0.92, 1.0)
            }
        }
        return SIMD4(rgb.x, rgb.y, rgb.z, brightness)
    }

    private static func randomDirection(rng: inout SeededGenerator) -> SIMD3<Float> {
        let z = rng.nextFloat() * 2 - 1
        let theta = rng.nextFloat() * Float.pi * 2
        let r = sqrt(max(0, 1 - z * z))
        return SIMD3(r * cos(theta), r * sin(theta), z)
    }

    private static func mix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> {
        a + (b - a) * t
    }

    private static func holographicColor(_ colorSeed: Float) -> SIMD4<Float> {
        let hue = 195 + colorSeed * 35
        let lightness = (55 + colorSeed * 40) / 100
        let rgb = hslToRGB(hue: hue, saturation: 1, lightness: lightness)
        return SIMD4(rgb.x, rgb.y, rgb.z, 1)
    }

    private static func hslToRGB(hue: Float, saturation: Float, lightness: Float) -> SIMD3<Float> {
        let c = (1 - abs(2 * lightness - 1)) * saturation
        let h = hue / 60
        let x = c * (1 - abs(h.truncatingRemainder(dividingBy: 2) - 1))
        let m = lightness - c / 2
        let rgb: SIMD3<Float>
        switch h {
        case 0..<1: rgb = SIMD3(c, x, 0)
        case 1..<2: rgb = SIMD3(x, c, 0)
        case 2..<3: rgb = SIMD3(0, c, x)
        case 3..<4: rgb = SIMD3(0, x, c)
        case 4..<5: rgb = SIMD3(x, 0, c)
        default: rgb = SIMD3(c, 0, x)
        }
        return rgb + SIMD3(repeating: m)
    }
}

/// Matches the HTML reference LCG so holographic particle identities stay reproducible.
struct HTMLReferenceGenerator {
    private var state: Int64

    init(seed: Int64) {
        self.state = seed
    }

    mutating func nextFloat() -> Float {
        state = (state * 16807) % 2147483647
        return Float(state) / Float(2147483647)
    }
}

struct SeededGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        self.state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    mutating func nextFloat() -> Float {
        Float(next() >> 40) / Float(1 << 24)
    }
}
