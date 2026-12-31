import AppKit
import SwiftUI

@MainActor
final class AppCoordinator: NSObject {
    private let windowController: FloatingWindowController
    private let interactionController: OrbInteractionController
    private var statusItem: NSStatusItem?
    private var debugWindow: NSWindow?
    private var hasStarted = false

    override init() {
        let interactionController = OrbInteractionController()
        self.interactionController = interactionController
        self.windowController = FloatingWindowController(interactionController: interactionController)
        super.init()

        interactionController.contextMenuProvider = { [weak self] in
            self?.makeMenu() ?? NSMenu()
        }
        interactionController.onSingleClick = {
            // Visualization-state clicks arrive in a later milestone.
        }
        interactionController.onDoubleClick = {
            // Shape morphing arrives in a later milestone.
        }
    }

    func start() {
        NSApp.setActivationPolicy(.accessory)
        if !hasStarted {
            configureStatusItem()
            hasStarted = true
        }
        windowController.show()
    }

    func stop() {
        windowController.persistCurrentPosition()
    }

    private func configureStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = NSImage(
                systemSymbolName: "circle.fill",
                accessibilityDescription: "Floating Assistant"
            )
            button.image?.isTemplate = true
            button.toolTip = "Floating Assistant"
        }
        item.menu = makeMenu()
        statusItem = item
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()

        let visibilityTitle = windowController.isVisible ? "Hide Visualization" : "Show Visualization"
        menu.addItem(withTitle: visibilityTitle, action: #selector(toggleVisibility), keyEquivalent: "")
        menu.addItem(alwaysOnTopItem())
        menu.addItem(withTitle: "Open Development Controls", action: #selector(openDevelopmentControls), keyEquivalent: "")
        menu.addItem(withTitle: "Reset Window Position", action: #selector(resetWindowPosition), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Floating Assistant", action: #selector(quit), keyEquivalent: "q")

        menu.items.forEach { $0.target = self }
        return menu
    }

    private func alwaysOnTopItem() -> NSMenuItem {
        let item = NSMenuItem(
            title: "Always on Top",
            action: #selector(toggleAlwaysOnTop),
            keyEquivalent: ""
        )
        item.state = windowController.alwaysOnTop ? .on : .off
        return item
    }

    @objc
    private func toggleVisibility() {
        windowController.toggleVisibility()
        statusItem?.menu = makeMenu()
    }

    @objc
    private func toggleAlwaysOnTop() {
        windowController.setAlwaysOnTop(!windowController.alwaysOnTop)
        statusItem?.menu = makeMenu()
    }

    @objc
    private func openDevelopmentControls() {
        if debugWindow == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 420, height: 220),
                styleMask: [.titled, .closable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            window.title = "Development Controls"
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: DebugPlaceholderView())
            window.center()
            debugWindow = window
        }

        NSApp.activate()
        debugWindow?.makeKeyAndOrderFront(nil)
    }

    @objc
    private func resetWindowPosition() {
        windowController.resetPosition()
    }

    @objc
    private func quit() {
        windowController.persistCurrentPosition()
        NSApp.terminate(nil)
    }
}
