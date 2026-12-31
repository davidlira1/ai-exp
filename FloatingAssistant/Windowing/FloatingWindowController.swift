import AppKit
import SwiftUI

@MainActor
final class FloatingWindowController: NSObject, NSWindowDelegate {
    let panel: FloatingPanel
    let interactionController: OrbInteractionController
    let configuration: RenderConfiguration
    let session: VisualizationSession
    let metalView: MetalParticleView

    private let positionStore: WindowPositionStore
    private let containerView: OrbContainerView
    private var isAlwaysOnTop = true

    var isVisible: Bool {
        panel.isVisible
    }

    var alwaysOnTop: Bool {
        isAlwaysOnTop
    }

    init(
        positionStore: WindowPositionStore = WindowPositionStore(),
        interactionController: OrbInteractionController = OrbInteractionController(),
        configuration: RenderConfiguration = RenderConfiguration(),
        session: VisualizationSession
    ) {
        self.positionStore = positionStore
        self.interactionController = interactionController
        self.configuration = configuration
        self.session = session

        let size = WindowMetrics.renderingSurfaceSize
        let panel = FloatingPanel(contentRect: NSRect(origin: .zero, size: size))
        self.panel = panel

        let container = OrbContainerView(
            frame: NSRect(origin: .zero, size: size),
            interactionController: interactionController
        )
        self.containerView = container

        let metalView = MetalParticleView(frame: container.bounds, configuration: configuration, session: session)
        metalView.autoresizingMask = [.width, .height]
        container.addSubview(metalView)
        self.metalView = metalView

        super.init()

        interactionController.attach(to: panel)
        interactionController.onDragEnded = { [weak self] in
            self?.persistCurrentPosition()
        }

        panel.contentView = container
        panel.delegate = self
        panel.setContentSize(size)

        restoreOrPlaceWindow()
        observeScreenChanges()
    }

    func show() {
        metalView.setRenderingPaused(false)
        panel.orderFrontRegardless()
    }

    func hide() {
        persistCurrentPosition()
        metalView.setRenderingPaused(true)
        panel.orderOut(nil)
    }

    func toggleVisibility() {
        if panel.isVisible {
            hide()
        } else {
            show()
        }
    }

    func setAlwaysOnTop(_ enabled: Bool) {
        isAlwaysOnTop = enabled
        panel.level = enabled ? .floating : .normal
        if panel.isVisible {
            panel.orderFrontRegardless()
        }
    }

    func resetPosition() {
        positionStore.clear()
        applyOrigin(defaultOrigin())
        persistCurrentPosition()
        show()
    }

    func persistCurrentPosition() {
        positionStore.save(origin: panel.frame.origin)
    }

    func windowDidMove(_ notification: Notification) {
        persistCurrentPosition()
    }

    private func restoreOrPlaceWindow() {
        let restored = positionStore.loadOrigin().map { origin in
            WindowPositionStore.clampedOrigin(
                origin: origin,
                windowSize: panel.frame.size,
                screenFrames: currentScreenFrames()
            )
        }

        applyOrigin(restored ?? defaultOrigin())
    }

    private func defaultOrigin() -> CGPoint {
        let screenFrame = primaryScreenFrame()
        return WindowPositionStore.defaultOrigin(
            windowSize: panel.frame.size,
            screenFrame: screenFrame
        )
    }

    private func applyOrigin(_ origin: CGPoint) {
        let clamped = WindowPositionStore.clampedOrigin(
            origin: origin,
            windowSize: panel.frame.size,
            screenFrames: currentScreenFrames()
        )
        panel.setFrameOrigin(clamped)
    }

    private func observeScreenChanges() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersDidChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }

    @objc
    private func screenParametersDidChange(_ notification: Notification) {
        applyOrigin(panel.frame.origin)
        persistCurrentPosition()
    }

    private func currentScreenFrames() -> [CGRect] {
        NSScreen.screens.map(\.visibleFrame)
    }

    private func primaryScreenFrame() -> CGRect {
        NSScreen.screens.first?.visibleFrame
            ?? NSScreen.main?.visibleFrame
            ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
    }
}
