import AppKit
import SwiftUI

extension NSWindow {
    /// Holt das Fenster samt App nach vorn. macOS darf das Aktivieren ablehnen; dann
    /// liegt es wenigstens über den anderen Fenstern.
    func focus() {
        NSApp.activate(ignoringOtherApps: true)
        makeKeyAndOrderFront(nil)
        orderFrontRegardless()
    }

    /// Durchsichtiges Fenster ohne Titelleiste; den Hintergrund zeichnet `WindowBackdrop`.
    static func glass(
        size: NSSize, title: String = "Better Trackpad", minimizable: Bool = true, content: some View, delegate: NSWindowDelegate
    ) -> NSWindow {
        var style: NSWindow.StyleMask = [.titled, .closable, .fullSizeContentView]
        if minimizable { style.insert(.miniaturizable) }
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: style, backing: .buffered, defer: false)
        window.title = title
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        // Nicht `isMovableByWindowBackground`: Unter macOS 26 ziehen damit auch Regler das
        // Fenster mit. Stattdessen verschiebt es nur, wer den Hintergrund greift.
        window.isMovableByWindowBackground = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.isReleasedWhenClosed = false
        window.delegate = delegate
        window.contentView = NSHostingView(rootView: content)
        window.center()
        return window
    }
}
