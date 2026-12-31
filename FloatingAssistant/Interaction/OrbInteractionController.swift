import AppKit

/// Distinguishes click, drag, and context-menu gestures on the floating orb.
@MainActor
final class OrbInteractionController {
    var onDragEnded: (() -> Void)?
    var onSingleClick: (() -> Void)?
    var onDoubleClick: (() -> Void)?
    var contextMenuProvider: (() -> NSMenu)?

    private weak var window: NSWindow?
    private var mouseDownScreenPoint: NSPoint?
    private var windowOriginAtMouseDown: NSPoint?
    private var didDrag = false

    func attach(to window: NSWindow) {
        self.window = window
    }

    func mouseDown(with event: NSEvent) {
        mouseDownScreenPoint = NSEvent.mouseLocation
        windowOriginAtMouseDown = window?.frame.origin
        didDrag = false
    }

    func mouseDragged(with event: NSEvent) {
        guard let window,
              let startMouse = mouseDownScreenPoint,
              let startOrigin = windowOriginAtMouseDown else {
            return
        }

        let current = NSEvent.mouseLocation
        let deltaX = current.x - startMouse.x
        let deltaY = current.y - startMouse.y

        if hypot(deltaX, deltaY) >= WindowMetrics.dragThreshold {
            didDrag = true
        }

        guard didDrag else { return }

        window.setFrameOrigin(
            NSPoint(
                x: startOrigin.x + deltaX,
                y: startOrigin.y + deltaY
            )
        )
    }

    func mouseUp(with event: NSEvent) {
        defer {
            mouseDownScreenPoint = nil
            windowOriginAtMouseDown = nil
        }

        if didDrag {
            onDragEnded?()
            return
        }

        if event.clickCount >= 2 {
            onDoubleClick?()
        } else {
            onSingleClick?()
        }
    }

    func rightMouseDown(with event: NSEvent, in view: NSView) {
        guard let menu = contextMenuProvider?() else { return }
        NSMenu.popUpContextMenu(menu, with: event, for: view)
    }
}
