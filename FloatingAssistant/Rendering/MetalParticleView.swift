import AppKit
import MetalKit

/// Transparent Metal surface that hosts the GPU particle renderer.
final class MetalParticleView: MTKView {
    private var particleRenderer: ParticleRenderer?

    init(frame frameRect: CGRect, configuration: RenderConfiguration, session: VisualizationSession) {
        let device = MTLCreateSystemDefaultDevice()
        super.init(frame: frameRect, device: device)

        guard let device else {
            fatalError("Metal is required for the particle visualization")
        }

        let renderer = ParticleRenderer(device: device, configuration: configuration, session: session)
        particleRenderer = renderer
        delegate = renderer

        configureTransparency()
        framebufferOnly = false
        colorPixelFormat = .bgra8Unorm
        clearColor = MTLClearColorMake(0, 0, 0, 0)
        preferredFramesPerSecond = 60
        enableSetNeedsDisplay = false
        isPaused = false
        autoResizeDrawable = true
        depthStencilPixelFormat = .invalid
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isOpaque: Bool { false }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        configureTransparency()
        window?.isOpaque = false
        window?.backgroundColor = .clear
    }

    func setRenderingPaused(_ paused: Bool) {
        isPaused = paused
    }

    var renderer: ParticleRenderer? {
        particleRenderer
    }

    private func configureTransparency() {
        wantsLayer = true
        layer?.isOpaque = false
        layer?.backgroundColor = NSColor.clear.cgColor
        if let metalLayer = layer as? CAMetalLayer {
            metalLayer.isOpaque = false
            metalLayer.framebufferOnly = false
            metalLayer.pixelFormat = .bgra8Unorm
        }
    }
}
