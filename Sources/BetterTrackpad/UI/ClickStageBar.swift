import AppKit
import GestureCore
import SwiftUI

/// Drei Abschnitte: aufgelegt, erster Klick, zweiter Klick. Leuchtet live mit.
struct ClickStageBar: NSViewRepresentable {
    static let height: CGFloat = 8

    var feed: TouchFeed

    func makeNSView(context: Context) -> ClickStageBarView {
        let view = ClickStageBarView()
        feed.add(view)
        return view
    }

    func updateNSView(_ view: ClickStageBarView, context: Context) {}
}

final class ClickStageBarView: NSView, TouchDisplay {
    private let segments = (0..<3).map { _ in CALayer() }
    private var lit = 0

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        segments.forEach { layer?.addSublayer($0) }
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) wird nicht benutzt") }

    override func layout() {
        super.layout()
        redraw()
    }

    /// Als Druck steht hier die Klickstufe, siehe `MultitouchMonitor`.
    func show(_ touches: [Touch]) {
        let next = touches.map { Int($0.pressure) + 1 }.max() ?? 0
        guard next != lit else { return }
        lit = next
        redraw()
    }

    private func redraw() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let gap: CGFloat = 4
        let width = (bounds.width - 2 * gap) / 3
        for (index, segment) in segments.enumerated() {
            segment.frame = CGRect(x: CGFloat(index) * (width + gap), y: 0, width: width, height: bounds.height)
            segment.cornerRadius = bounds.height / 2
            segment.backgroundColor = (index < lit
                ? PressureMeter.colors[index] : NSColor.white.withAlphaComponent(0.15)).cgColor
        }
        CATransaction.commit()
    }
}
