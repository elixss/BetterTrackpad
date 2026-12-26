import AppKit
import SwiftUI

/// Durchsichtiges Fenster über allen anderen. Es holt die App nicht nach vorn.
final class OverlayPanel: NSPanel {
    var onKey: ((NSEvent) -> Bool)?
    private var displayLink: CADisplayLink?

    init(frame: NSRect, content: some View) {
        super.init(
            contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .screenSaver
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        appearance = NSAppearance(named: .darkAqua)
        let view = NSHostingView(rootView: content)
        view.sizingOptions = []
        contentView = view
        // Solange die Einblendung offen ist, zeichnet ein ProMotion-Bildschirm mit 120 Hz.
        displayLink = view.displayLink(target: self, selector: #selector(keepRefreshing))
        displayLink?.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        displayLink?.add(to: .main, forMode: .common)
    }

    @objc private func keepRefreshing() {}

    override func orderOut(_ sender: Any?) {
        // Er hielte das Fenster sonst fest.
        displayLink?.invalidate()
        displayLink = nil
        super.orderOut(sender)
    }

    /// Der sichtbare Bereich des Bildschirms, auf dem der Zeiger steht.
    static var screenArea: NSRect {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        return screen?.visibleFrame ?? .zero
    }

    /// Nur wer bedienbar ist, bekommt auch Tasten.
    override var canBecomeKey: Bool { !ignoresMouseEvents }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, onKey?(event) == true { return }
        super.sendEvent(event)
    }
}
