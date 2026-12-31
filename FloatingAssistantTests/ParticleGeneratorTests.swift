import XCTest
import simd
@testable import FloatingAssistant

final class ParticleGeneratorTests: XCTestCase {
    func testParticleStrideMatchesPackedLayout() {
        XCTAssertEqual(MemoryLayout<Particle>.stride, 96)
        XCTAssertEqual(MemoryLayout<FaceAttributes>.stride, 80)
        XCTAssertEqual(MemoryLayout<RenderUniforms>.stride, 176)
        XCTAssertEqual(MemoryLayout<FaceUniforms>.stride, 48)
    }

    func testHolographicGeneratorProducesStableSphereParticles() {
        let particles = ParticleGenerator.makeParticles(count: 650, preset: .holographic)
        XCTAssertEqual(particles.count, 650)

        let radii = particles.map { length(SIMD3($0.restSeed.x, $0.restSeed.y, $0.restSeed.z)) }
        XCTAssertEqual(radii.min() ?? 0, 1, accuracy: 0.001)
        XCTAssertEqual(radii.max() ?? 0, 1, accuracy: 0.001)

        let first = particles[0]
        let again = ParticleGenerator.makeParticles(count: 650, preset: .holographic)[0]
        XCTAssertEqual(first.orbit.x, again.orbit.x)
        XCTAssertEqual(first.orbit.y, again.orbit.y)
        XCTAssertEqual(first.orbit.z, again.orbit.z)
        XCTAssertEqual(first.orbit.w, again.orbit.w)

        // HTML LCG seed 78, first particle identities.
        XCTAssertEqual(first.orbit.x, 0.003835613, accuracy: 0.00001)
        XCTAssertEqual(first.orbit.y, -0.48010505, accuracy: 0.00001)
        XCTAssertEqual(first.orbit.z, 0.93721513, accuracy: 0.00001)
        XCTAssertEqual(first.orbit.w, 0.77471029, accuracy: 0.00001)
        XCTAssertEqual(first.restSeed.y, 0.48010505, accuracy: 0.00001)
    }

    func testPlasmaGeneratorProducesRequestedCountAndStablePopulations() {
        let particles = ParticleGenerator.makeParticles(count: 18000, preset: .plasma)
        XCTAssertEqual(particles.count, 18000)

        let populations = Dictionary(grouping: particles, by: { Int($0.meta.x) })
        XCTAssertGreaterThan(populations[Int(ParticlePopulationInner)]?.count ?? 0, 0)
        XCTAssertGreaterThan(populations[Int(ParticlePopulationMain)]?.count ?? 0, 0)
        XCTAssertGreaterThan(populations[Int(ParticlePopulationOuter)]?.count ?? 0, 0)
        XCTAssertGreaterThan(populations[Int(ParticlePopulationFilament)]?.count ?? 0, 0)
        XCTAssertGreaterThan(populations[Int(ParticlePopulationHaze)]?.count ?? 0, 0)
    }

    func testSphereShapeProviderReturnsOneTargetPerParticle() {
        let targets = SphereShapeProvider().makeTargets(count: 512)
        XCTAssertEqual(targets.count, 512)
    }

    func testHolographicMorphPoolKeepsPrimaryOrbIdentities() {
        let set = ParticleGenerator.makeHolographicSet()
        XCTAssertEqual(set.particles.count, ParticleGenerator.holographicParticleCount)
        XCTAssertEqual(set.faces.count, ParticleGenerator.holographicParticleCount)
        XCTAssertEqual(set.particles[0].meta.w, 1)
        XCTAssertEqual(set.particles[649].meta.w, 1)
        XCTAssertEqual(set.particles[650].meta.w, 0)
        XCTAssertEqual(FaceTargetStore.loadTargets().count, 10_067)
    }
}

