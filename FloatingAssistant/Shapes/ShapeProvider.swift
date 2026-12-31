import simd

/// Supplies normalized 3D target positions for a particle formation.
protocol ShapeProvider {
    func makeTargets(count: Int) -> [SIMD3<Float>]
}
