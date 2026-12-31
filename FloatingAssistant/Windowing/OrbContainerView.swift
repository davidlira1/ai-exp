import AppKit

/// Transparent AppKit container that owns hit-testing and pointer gestures.
final class OrbContainerView: NSView {
    let interactionController: OrbInteractionController

    init(frame frameRect: NSRect, interactionController: OrbInteractionController) {
        self.interactionController = interactionController
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.isOpaque = false
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isOpaque: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func mouseDown(with event: NSEvent) {
        interactionController.mouseDown(with: event)
    }

    override func mouseDragged(with event: NSEvent) {
        interactionController.mouseDragged(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        interactionController.mouseUp(with: event)
    }

    override func rightMouseDown(with event: NSEvent) {
        interactionController.rightMouseDown(with: event, in: self)
    }
}
