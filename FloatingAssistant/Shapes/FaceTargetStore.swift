import Foundation
import simd

enum FaceTargetStore {
    static let expectedCount = 10_067

    static func loadTargets(bundle: Bundle = .main) -> [SIMD4<Float>] {
        guard let url = bundle.url(forResource: "FaceTargets", withExtension: "bin") else {
            fatalError("Missing FaceTargets.bin in the app bundle")
        }
        guard let data = try? Data(contentsOf: url) else {
            fatalError("Unable to read FaceTargets.bin")
        }
        let floatCount = data.count / MemoryLayout<Float>.stride
        guard floatCount == expectedCount * 4 else {
            fatalError("FaceTargets.bin has unexpected length \(data.count)")
        }

        return data.withUnsafeBytes { raw in
            let floats = raw.bindMemory(to: Float.self)
            var targets: [SIMD4<Float>] = []
            targets.reserveCapacity(expectedCount)
            for index in 0..<expectedCount {
                let base = index * 4
                targets.append(SIMD4(floats[base], floats[base + 1], floats[base + 2], floats[base + 3]))
            }
            return targets
        }
    }
}
