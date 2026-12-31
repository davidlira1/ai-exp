import Metal
import MetalKit
import simd

@MainActor
final class ParticleRenderer: NSObject, MTKViewDelegate {
    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let configuration: RenderConfiguration
    private let session: VisualizationSession

    private var buffers: ParticleBuffers
    private var uniformBuffer: MTLBuffer
    private var faceUniformBuffer: MTLBuffer
    private var bloomUniformBuffer: MTLBuffer

    private var computePipeline: MTLComputePipelineState
    private var particlePipeline: MTLRenderPipelineState
    private var streamPipeline: MTLRenderPipelineState
    private var corePipeline: MTLRenderPipelineState
    private var brightPipeline: MTLRenderPipelineState
    private var blurPipeline: MTLRenderPipelineState
    private var compositePipeline: MTLRenderPipelineState

    private var sceneTexture: MTLTexture?
    private var bloomTextureA: MTLTexture?
    private var bloomTextureB: MTLTexture?
    private var textureSize = CGSize.zero

    private var lastFrameTime = CACurrentMediaTime()
    private var frozenTime: Float = 0
    private var angularPhase: Float = 0
    private var streamPhase: Float = 0
    private var generatedParticleCount: Int
    private var generatedPreset: VisualizationPreset
    private var framesSinceFPSUpdate = 0
    private var fpsWindowStart = CACurrentMediaTime()
    private var renderedFrames = 0
    private var didCaptureFrame = false
    private var capturedFrameCount = 0
    private var captureTexture: MTLTexture?

    private(set) var currentFPS: Double = 0

    init(device: MTLDevice, configuration: RenderConfiguration, session: VisualizationSession) {
        self.device = device
        self.configuration = configuration
        self.session = session
        guard let commandQueue = device.makeCommandQueue() else {
            fatalError("Unable to create Metal command queue")
        }
        self.commandQueue = commandQueue

        let library = device.makeDefaultLibrary()
        guard let library else {
            fatalError("Unable to load Metal library")
        }

        computePipeline = try! device.makeComputePipelineState(function: library.makeFunction(name: "updateParticles")!)
        particlePipeline = Self.makeParticlePipeline(device: device, library: library, fragment: "particleFragment", vertex: "particleVertex")
        streamPipeline = Self.makeParticlePipeline(device: device, library: library, fragment: "streamFragment", vertex: "streamVertex")
        corePipeline = Self.makeParticlePipeline(device: device, library: library, fragment: "coreFragment", vertex: "coreVertex")
        brightPipeline = Self.makeBlitPipeline(device: device, library: library, fragment: "brightPassFragment")
        blurPipeline = Self.makeBlitPipeline(device: device, library: library, fragment: "blurFragment")
        compositePipeline = Self.makeCompositePipeline(device: device, library: library)

        if configuration.preset == .holographic {
            let set = ParticleGenerator.makeHolographicSet(count: configuration.particleCount)
            buffers = ParticleBuffers(device: device, particles: set.particles, faces: set.faces)
            generatedParticleCount = set.particles.count
        } else {
            let particles = ParticleGenerator.makeParticles(count: configuration.particleCount, preset: configuration.preset)
            buffers = ParticleBuffers(device: device, particles: particles)
            generatedParticleCount = particles.count
        }
        generatedPreset = configuration.preset

        uniformBuffer = device.makeBuffer(length: MemoryLayout<RenderUniforms>.stride, options: .storageModeShared)!
        faceUniformBuffer = device.makeBuffer(length: MemoryLayout<FaceUniforms>.stride, options: .storageModeShared)!
        bloomUniformBuffer = device.makeBuffer(length: MemoryLayout<BloomUniforms>.stride, options: .storageModeShared)!
        uniformBuffer.label = "RenderUniforms"
        faceUniformBuffer.label = "FaceUniforms"
        bloomUniformBuffer.label = "BloomUniforms"

        super.init()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        rebuildOffscreenTextures(size: size)
    }

    func draw(in view: MTKView) {
        rebuildParticlesIfNeeded()

        let drawableSize = view.drawableSize
        if sceneTexture == nil || textureSize != drawableSize {
            rebuildOffscreenTextures(size: drawableSize)
        }

        guard
            let drawable = view.currentDrawable,
            let sceneTexture,
            let bloomTextureA,
            let bloomTextureB,
            let commandBuffer = commandQueue.makeCommandBuffer()
        else {
            return
        }

        let now = CACurrentMediaTime()
        let delta = min(Float(now - lastFrameTime), 0.05)
        lastFrameTime = now
        if !configuration.isPaused {
            frozenTime += delta
            if configuration.preset == .holographic {
                angularPhase += delta * 0.4 * configuration.rotationMultiplier
                streamPhase += delta * 0.12 * configuration.rotationMultiplier
            }
        }
        session.update(time: frozenTime, deltaTime: configuration.isPaused ? 0 : delta)
        updateFPS(now: now)

        var uniforms = makeUniforms(view: view, time: frozenTime, deltaTime: delta)
        memcpy(uniformBuffer.contents(), &uniforms, MemoryLayout<RenderUniforms>.stride)
        var faceUniforms = makeFaceUniforms()
        memcpy(faceUniformBuffer.contents(), &faceUniforms, MemoryLayout<FaceUniforms>.stride)

        if let compute = commandBuffer.makeComputeCommandEncoder() {
            compute.setComputePipelineState(computePipeline)
            compute.setBuffer(buffers.particleBuffer, offset: 0, index: 0)
            compute.setBuffer(uniformBuffer, offset: 0, index: 1)
            compute.setBuffer(buffers.faceBuffer, offset: 0, index: 2)
            compute.setBuffer(faceUniformBuffer, offset: 0, index: 3)
            let width = computePipeline.threadExecutionWidth
            let threadsPerGroup = MTLSize(width: width, height: 1, depth: 1)
            let threads = MTLSize(width: buffers.particleCount, height: 1, depth: 1)
            compute.dispatchThreads(threads, threadsPerThreadgroup: threadsPerGroup)
            compute.endEncoding()
        }

        let scenePass = MTLRenderPassDescriptor()
        scenePass.colorAttachments[0].texture = sceneTexture
        scenePass.colorAttachments[0].loadAction = .clear
        scenePass.colorAttachments[0].storeAction = .store
        scenePass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)

        if let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: scenePass) {
            encoder.setRenderPipelineState(corePipeline)
            encoder.setVertexBuffer(uniformBuffer, offset: 0, index: 1)
            encoder.setFragmentBuffer(uniformBuffer, offset: 0, index: 1)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6)

            encoder.setRenderPipelineState(particlePipeline)
            encoder.setVertexBuffer(buffers.particleBuffer, offset: 0, index: 0)
            encoder.setVertexBuffer(uniformBuffer, offset: 0, index: 1)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: buffers.particleCount)

            if configuration.preset == .holographic && session.shape.smoothedAmount < 0.995 {
                encoder.setRenderPipelineState(streamPipeline)
                encoder.setVertexBuffer(uniformBuffer, offset: 0, index: 1)
                encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: 5 * 180)
            }
            encoder.endEncoding()
        }

        encodeBloom(
            commandBuffer: commandBuffer,
            sceneTexture: sceneTexture,
            bloomTextureA: bloomTextureA,
            bloomTextureB: bloomTextureB
        )

        if let drawablePass = view.currentRenderPassDescriptor,
           let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: drawablePass) {
            var bloomUniforms = BloomUniforms(
                texelSize: SIMD4(0, 0, configuration.glowIntensity, 0)
            )
            memcpy(bloomUniformBuffer.contents(), &bloomUniforms, MemoryLayout<BloomUniforms>.stride)

            encoder.setRenderPipelineState(compositePipeline)
            encoder.setFragmentTexture(sceneTexture, index: 0)
            encoder.setFragmentTexture(bloomTextureA, index: 1)
            encoder.setFragmentBuffer(bloomUniformBuffer, offset: 0, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
        }

        renderedFrames += 1
        if shouldCaptureFrame, let captureTexture {
            if let blit = commandBuffer.makeBlitCommandEncoder() {
                blit.copy(from: drawable.texture, to: captureTexture)
                blit.endEncoding()
            }
            let fps = currentFPS
            let captureIndex = capturedFrameCount
            commandBuffer.addCompletedHandler { _ in
                let path = FrameCapture.path(forCaptureIndex: captureIndex)
                FrameCapture.writePNG(texture: captureTexture, to: path)
                if captureIndex == 0, let requested = FrameCapture.requestedPath {
                    let fpsPath = (requested as NSString).deletingPathExtension + "-fps.txt"
                    try? String(format: "%.1f", fps).write(toFile: fpsPath, atomically: true, encoding: .utf8)
                }
            }
            capturedFrameCount += 1
            if capturedFrameCount >= FrameCapture.requestedFrameCount {
                didCaptureFrame = true
            }
        }

        commandBuffer.present(drawable)
        commandBuffer.commit()
    }

    private var shouldCaptureFrame: Bool {
        guard FrameCapture.requestedPath != nil, !didCaptureFrame else { return false }
        return FrameCapture.shouldCapture(renderedFrames: renderedFrames, capturedFrameCount: capturedFrameCount)
    }

    private func rebuildParticlesIfNeeded() {
        let range = configuration.particleCountRange
        let requested = min(max(configuration.particleCount, range.lowerBound), range.upperBound)
        guard requested != generatedParticleCount || configuration.preset != generatedPreset else { return }
        if configuration.preset == .holographic {
            let set = ParticleGenerator.makeHolographicSet(count: requested)
            buffers.rebuild(device: device, particles: set.particles, faces: set.faces)
            generatedParticleCount = set.particles.count
        } else {
            let particles = ParticleGenerator.makeParticles(count: requested, preset: configuration.preset)
            buffers.rebuild(device: device, particles: particles)
            generatedParticleCount = particles.count
        }
        generatedPreset = configuration.preset
    }

    private func makeFaceUniforms() -> FaceUniforms {
        let morph = session.shape.amount
        let smooth = session.shape.smoothedAmount
        var uniforms = FaceUniforms()
        uniforms.morph = SIMD4(
            morph,
            smooth,
            session.faceYawRadians,
            configuration.lightContrast ? 1 : 0
        )
        uniforms.pose = SIMD4(
            session.speech.pose.jaw,
            session.speech.pose.open,
            session.speech.pose.spread,
            session.speech.pose.round
        )
        uniforms.expression = SIMD4(
            session.expression.blink,
            session.expression.smile,
            0,
            0
        )
        return uniforms
    }

    private func makeUniforms(view: MTKView, time: Float, deltaTime: Float) -> RenderUniforms {
        let drawableSize = view.drawableSize
        let scale = Float(view.window?.backingScaleFactor ?? (drawableSize.height / max(view.bounds.height, 1)))
        let orbRadiusPoints = configuration.orbRadius
        let viewProjection: simd_float4x4
        if configuration.preset == .holographic {
            let halfWidth = (Float(view.bounds.width) * 0.5) / max(orbRadiusPoints, 1)
            let halfHeight = (Float(view.bounds.height) * 0.5) / max(orbRadiusPoints, 1)
            viewProjection = Self.orthographic(halfWidth: halfWidth, halfHeight: halfHeight, near: -4, far: 4)
        } else {
            let cameraDistance: Float = 3.35
            let halfHeightWorld = (Float(drawableSize.height) * 0.5) / max(orbRadiusPoints * scale, 1)
            let fov = 2 * atan(halfHeightWorld / cameraDistance)
            let projection = Self.perspective(
                fovY: fov,
                aspect: Float(drawableSize.width / max(drawableSize.height, 1)),
                near: 0.1,
                far: 20
            )
            let viewMatrix = Self.lookAt(
                eye: SIMD3(0, 0.08, cameraDistance),
                center: SIMD3(0, 0, 0),
                up: SIMD3(0, 1, 0)
            )
            viewProjection = projection * viewMatrix
        }

        var uniforms = RenderUniforms()
        uniforms.viewProjection = viewProjection
        uniforms.viewportTime = SIMD4(Float(drawableSize.width), Float(drawableSize.height), time, deltaTime)
        uniforms.visual0 = SIMD4(
            configuration.particleSize,
            configuration.coreIntensity,
            configuration.glowIntensity,
            1.0
        )
        uniforms.visual1 = SIMD4(
            configuration.rotationSpeed,
            configuration.turbulence,
            configuration.outerParticleDensity,
            configuration.overallOpacity
        )
        uniforms.visual2 = SIMD4(
            configuration.hazeIntensity,
            configuration.filamentIntensity,
            configuration.filamentWidth,
            configuration.orbRadius
        )
        uniforms.visual3 = SIMD4(
            angularPhase,
            streamPhase,
            configuration.breathingMultiplier,
            configuration.preset.shaderValue
        )
        let morphSmooth = session.shape.smoothedAmount
        uniforms.visual4 = SIMD4(
            configuration.rotationMultiplier,
            configuration.streamOpacity,
            configuration.preset == .holographic ? (1 - morphSmooth) : 1,
            configuration.preset == .holographic ? (1 - morphSmooth) * (1 - morphSmooth) : 1
        )
        uniforms.flags = SIMD4(
            configuration.isPaused ? 1 : 0,
            Float(buffers.particleCount),
            0.035,
            scale
        )
        return uniforms
    }

    private func encodeBloom(
        commandBuffer: MTLCommandBuffer,
        sceneTexture: MTLTexture,
        bloomTextureA: MTLTexture,
        bloomTextureB: MTLTexture
    ) {
        encodeBlit(
            commandBuffer: commandBuffer,
            pipeline: brightPipeline,
            source: sceneTexture,
            destination: bloomTextureA,
            texelSize: SIMD2(0, 0)
        )
        encodeBlit(
            commandBuffer: commandBuffer,
            pipeline: blurPipeline,
            source: bloomTextureA,
            destination: bloomTextureB,
            texelSize: SIMD2(1 / Float(bloomTextureA.width), 0)
        )
        encodeBlit(
            commandBuffer: commandBuffer,
            pipeline: blurPipeline,
            source: bloomTextureB,
            destination: bloomTextureA,
            texelSize: SIMD2(0, 1 / Float(bloomTextureA.height))
        )
    }

    private func encodeBlit(
        commandBuffer: MTLCommandBuffer,
        pipeline: MTLRenderPipelineState,
        source: MTLTexture,
        destination: MTLTexture,
        texelSize: SIMD2<Float>
    ) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = destination
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)

        var uniforms = BloomUniforms(texelSize: SIMD4(texelSize.x, texelSize.y, configuration.glowIntensity, 0))
        memcpy(bloomUniformBuffer.contents(), &uniforms, MemoryLayout<BloomUniforms>.stride)

        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentTexture(source, index: 0)
        encoder.setFragmentBuffer(bloomUniformBuffer, offset: 0, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }

    private func rebuildOffscreenTextures(size: CGSize) {
        let width = max(Int(size.width), 1)
        let height = max(Int(size.height), 1)
        textureSize = size
        sceneTexture = makeTexture(width: width, height: height, pixelFormat: .rgba16Float, label: "SceneTexture")
        bloomTextureA = makeTexture(width: max(width / 2, 1), height: max(height / 2, 1), pixelFormat: .rgba16Float, label: "BloomA")
        bloomTextureB = makeTexture(width: max(width / 2, 1), height: max(height / 2, 1), pixelFormat: .rgba16Float, label: "BloomB")
        if FrameCapture.requestedPath != nil {
            captureTexture = makeTexture(
                width: width,
                height: height,
                pixelFormat: .bgra8Unorm,
                label: "CaptureTexture",
                storageMode: .shared,
                usage: [.shaderRead]
            )
        }
    }

    private func makeTexture(
        width: Int,
        height: Int,
        pixelFormat: MTLPixelFormat,
        label: String,
        storageMode: MTLStorageMode = .private,
        usage: MTLTextureUsage = [.renderTarget, .shaderRead]
    ) -> MTLTexture {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: pixelFormat,
            width: width,
            height: height,
            mipmapped: false
        )
        descriptor.usage = usage
        descriptor.storageMode = storageMode
        let texture = device.makeTexture(descriptor: descriptor)!
        texture.label = label
        return texture
    }

    private func updateFPS(now: CFTimeInterval) {
        framesSinceFPSUpdate += 1
        let elapsed = now - fpsWindowStart
        if elapsed >= 0.5 {
            currentFPS = Double(framesSinceFPSUpdate) / elapsed
            framesSinceFPSUpdate = 0
            fpsWindowStart = now
        }
    }

    private static func makeParticlePipeline(
        device: MTLDevice,
        library: MTLLibrary,
        fragment: String,
        vertex: String
    ) -> MTLRenderPipelineState {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: vertex)
        descriptor.fragmentFunction = library.makeFunction(name: fragment)
        descriptor.colorAttachments[0].pixelFormat = .rgba16Float
        descriptor.colorAttachments[0].isBlendingEnabled = true
        descriptor.colorAttachments[0].rgbBlendOperation = .add
        descriptor.colorAttachments[0].alphaBlendOperation = .add
        descriptor.colorAttachments[0].sourceRGBBlendFactor = .one
        descriptor.colorAttachments[0].destinationRGBBlendFactor = .one
        descriptor.colorAttachments[0].sourceAlphaBlendFactor = .one
        descriptor.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
        return try! device.makeRenderPipelineState(descriptor: descriptor)
    }

    private static func makeBlitPipeline(
        device: MTLDevice,
        library: MTLLibrary,
        fragment: String
    ) -> MTLRenderPipelineState {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "fullscreenVertex")
        descriptor.fragmentFunction = library.makeFunction(name: fragment)
        descriptor.colorAttachments[0].pixelFormat = .rgba16Float
        return try! device.makeRenderPipelineState(descriptor: descriptor)
    }

    private static func makeCompositePipeline(device: MTLDevice, library: MTLLibrary) -> MTLRenderPipelineState {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "fullscreenVertex")
        descriptor.fragmentFunction = library.makeFunction(name: "compositeFragment")
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        descriptor.colorAttachments[0].isBlendingEnabled = false
        return try! device.makeRenderPipelineState(descriptor: descriptor)
    }

    private static func perspective(fovY: Float, aspect: Float, near: Float, far: Float) -> simd_float4x4 {
        let y = 1 / tan(fovY * 0.5)
        let x = y / aspect
        let z = far / (near - far)
        return simd_float4x4(
            SIMD4(x, 0, 0, 0),
            SIMD4(0, y, 0, 0),
            SIMD4(0, 0, z, -1),
            SIMD4(0, 0, z * near, 0)
        )
    }

    private static func orthographic(halfWidth: Float, halfHeight: Float, near: Float, far: Float) -> simd_float4x4 {
        simd_float4x4(
            SIMD4(1 / halfWidth, 0, 0, 0),
            SIMD4(0, 1 / halfHeight, 0, 0),
            SIMD4(0, 0, 1 / (near - far), 0),
            SIMD4(0, 0, near / (near - far), 1)
        )
    }

    private static func lookAt(eye: SIMD3<Float>, center: SIMD3<Float>, up: SIMD3<Float>) -> simd_float4x4 {
        let z = simd_normalize(eye - center)
        let x = simd_normalize(simd_cross(up, z))
        let y = simd_cross(z, x)
        let translation = SIMD3(-simd_dot(x, eye), -simd_dot(y, eye), -simd_dot(z, eye))
        return simd_float4x4(
            SIMD4(x.x, y.x, z.x, 0),
            SIMD4(x.y, y.y, z.y, 0),
            SIMD4(x.z, y.z, z.z, 0),
            SIMD4(translation.x, translation.y, translation.z, 1)
        )
    }
}
