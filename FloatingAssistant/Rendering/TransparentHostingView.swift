import AppKit
import SwiftUI

/// Hosting view that keeps SwiftUI content visually transparent and
/// lets the AppKit container own mouse handling.
final class TransparentHostingView<Content: View>: NSHostingView<Content> {
    override var isOpaque: Bool { false }

    required init(rootView: Content) {
        super.init(rootView: rootView)
        configureTransparency()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        configureTransparency()
        window?.isOpaque = false
        window?.backgroundColor = .clear
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    private func configureTransparency() {
        wantsLayer = true
        layer?.isOpaque = false
        layer?.backgroundColor = NSColor.clear.cgColor
    }
}
