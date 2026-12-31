import Metal
import simd

final class ParticleBuffers {
    private(set) var particleBuffer: MTLBuffer
    private(set) var faceBuffer: MTLBuffer
    private(set) var particleCount: Int

    init(device: MTLDevice, particles: [Particle], faces: [FaceAttributes] = []) {
        self.particleCount = particles.count
        self.particleBuffer = Self.makeBuffer(device: device, particles: particles)
        self.faceBuffer = Self.makeFaceBuffer(device: device, faces: faces, count: particles.count)
    }

    func rebuild(device: MTLDevice, particles: [Particle], faces: [FaceAttributes] = []) {
        particleCount = particles.count
        particleBuffer = Self.makeBuffer(device: device, particles: particles)
        faceBuffer = Self.makeFaceBuffer(device: device, faces: faces, count: particles.count)
    }

    private static func makeBuffer(device: MTLDevice, particles: [Particle]) -> MTLBuffer {
        let length = MemoryLayout<Particle>.stride * max(particles.count, 1)
        guard let buffer = device.makeBuffer(bytes: particles, length: length, options: .storageModeShared) else {
            fatalError("Unable to allocate particle buffer")
        }
        buffer.label = "ParticleBuffer"
        return buffer
    }

    private static func makeFaceBuffer(device: MTLDevice, faces: [FaceAttributes], count: Int) -> MTLBuffer {
        let length = MemoryLayout<FaceAttributes>.stride * max(count, 1)
        let buffer: MTLBuffer
        if faces.isEmpty {
            buffer = device.makeBuffer(length: length, options: .storageModeShared)!
        } else {
            buffer = faces.withUnsafeBytes { raw in
                device.makeBuffer(bytes: raw.baseAddress!, length: length, options: .storageModeShared)!
            }
        }
        buffer.label = "FaceAttributes"
        return buffer
    }
}
