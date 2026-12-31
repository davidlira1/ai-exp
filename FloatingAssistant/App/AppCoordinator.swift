import AppKit
import SwiftUI

@MainActor
final class AppCoordinator: NSObject {
    private let windowController: FloatingWindowController
    private let interactionController: OrbInteractionController
    private let configuration: RenderConfiguration
    private let session: VisualizationSession
    private var statusItem: NSStatusItem?
    private var debugWindow: NSWindow?
    private var debugViewModel: DebugViewModel?
    private var hasStarted = false
    private var demoTasks: [Task<Void, Never>] = []

    override init() {
        let interactionController = OrbInteractionController()
        let configuration = RenderConfiguration()
        let session = VisualizationSession(configuration: configuration)
        self.interactionController = interactionController
        self.configuration = configuration
        self.session = session
        self.windowController = FloatingWindowController(
            interactionController: interactionController,
            configuration: configuration,
            session: session
        )
        super.init()

        interactionController.contextMenuProvider = { [weak self] in
            self?.makeMenu() ?? NSMenu()
        }
        interactionController.onSingleClick = {
            // Visualization-state clicks arrive in a later milestone.
        }
        interactionController.onDoubleClick = { [weak self] in
            self?.session.toggleShape()
        }
    }

    func start() {
        NSApp.setActivationPolicy(.accessory)
        if !hasStarted {
            configureStatusItem()
            hasStarted = true
        }
        windowController.show()
        startDemoIfRequested()
    }

    private func startDemoIfRequested() {
        guard ProcessInfo.processInfo.environment["FLOATING_ASSISTANT_DEMO"] == "cycle" else { return }
        demoTasks.append(Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(800))
            session.formFace()
            try? await Task.sleep(for: .milliseconds(1600))
            session.speakSample()
            try? await Task.sleep(for: .milliseconds(4200))
            session.formOrb()
        })
    }

    func stop() {
        session.shutdownSpeechEngine()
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
            let viewModel = DebugViewModel(
                configuration: configuration,
                renderer: windowController.metalView.renderer,
                session: session
            )
            debugViewModel = viewModel
            window.contentView = NSHostingView(
                rootView: DebugControlView(viewModel: viewModel, configuration: configuration, session: session)
            )
            window.setContentSize(NSSize(width: 440, height: 860))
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
        stop()
        NSApp.terminate(nil)
    }
}
