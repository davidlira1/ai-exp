import simd

/// Spherical volume targets used by the idle energy orb.
struct SphereShapeProvider: ShapeProvider {
    func makeTargets(count: Int) -> [SIMD3<Float>] {
        ParticleGenerator.makeParticles(count: count, preset: .holographic).map { particle in
            SIMD3(particle.restSeed.x, particle.restSeed.y, particle.restSeed.z)
        }
    }
}
