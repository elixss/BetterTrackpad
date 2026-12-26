import AppKit

/// Unsichtbares Fenster, das während einer Geste unter dem Zeiger liegt.
///
/// macOS meldet den zweiten Klick nur dem Fenster, das auch den ersten bekommen hat, und nur
/// wenn es danach fragt. Zugleich trifft so kein Klick die App darunter.
@MainActor
final class ClickShield {
    /// 0 ohne Klick, 1 nach dem ersten, 2 nach dem zweiten. `isOwned` heißt, dass schon der
    /// erste Klick hier ankam.
    var onStage: ((Int, _ isOwned: Bool) -> Void)?
    private var panel: NSPanel?
    private var monitor: Any?

    func show() {
        guard panel == nil else { return }
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        guard let frame = screen?.frame else { return }
        let panel = NSPanel(
            contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        // Ganz durchsichtige Fenster lassen Klicks durch.
        panel.backgroundColor = NSColor.black.withAlphaComponent(0.005)
        panel.hasShadow = false
        panel.level = .popUpMenu
        panel.ignoresMouseEvents = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let view = ClickShieldView()
        view.pressureConfiguration = NSPressureConfiguration(pressureBehavior: .primaryDeepDrag)
        view.onStage = { [weak self] in self?.onStage?($0, true) }
        panel.contentView = view
        panel.orderFrontRegardless()
        self.panel = panel
        // Kam der erste Klick vor der Geste, gehört er noch der anderen App.
        monitor = NSEvent.addGlobalMonitorForEvents(matching: .pressure) { [weak self] event in
            let stage = event.stage
            MainActor.assumeIsolated { self?.onStage?(stage, false) }
        }
    }

    func hide() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        panel?.orderOut(nil)
        panel = nil
    }
}

final class ClickShieldView: NSView {
    var onStage: ((Int) -> Void)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        // Falls der Klick schneller war als die Voreinstellung der Fläche.
        pressureConfiguration?.set()
        onStage?(1)
    }

    override func pressureChange(with event: NSEvent) { onStage?(event.stage) }

    override func mouseUp(with event: NSEvent) { onStage?(0) }

    // Nichts davon soll weitergereicht werden.
    override func rightMouseDown(with event: NSEvent) {}
    override func scrollWheel(with event: NSEvent) {}
}
