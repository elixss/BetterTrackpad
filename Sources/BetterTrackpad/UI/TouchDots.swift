import AppKit
import GestureCore
import SwiftUI

@MainActor
protocol TouchDisplay: NSView {
    func show(_ touches: [Touch])
}

/// Reicht die Finger direkt an die Punkte weiter. Bewusst an SwiftUI vorbei: Über
/// `@Published` baute jede Fingerbewegung das ganze Fenster neu auf.
@MainActor
final class TouchFeed {
    private let views = NSHashTable<NSView>.weakObjects()
    private var touches: [Touch] = []

    func add(_ view: some TouchDisplay) {
        views.add(view)
        view.show(touches)
    }

    func send(_ touches: [Touch]) {
        self.touches = touches
        for view in views.allObjects { (view as? any TouchDisplay)?.show(touches) }
    }
}

/// Die Finger auf dem Trackpad in Echtzeit.
struct TouchDots: NSViewRepresentable {
    enum Style {
        case dot
        /// Kleiner und durchsichtig, damit Symbole darunter lesbar bleiben.
        case ring
    }

    var feed: TouchFeed
    var style = Style.dot

    func makeNSView(context: Context) -> TouchDotsView {
        let view = TouchDotsView(style: style)
        feed.add(view)
        return view
    }

    func updateNSView(_ view: TouchDotsView, context: Context) {}
}

final class TouchDotsView: NSView, TouchDisplay {
    private let style: TouchDots.Style
    private var dots: [CALayer] = []
    private var touches: [Touch] = []

    init(style: TouchDots.Style) {
        self.style = style
        super.init(frame: .zero)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) wird nicht benutzt") }

    /// Klicks gehen an die Felder darunter.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Die Größe steht erst nach dem ersten `show` fest.
    override func layout() {
        super.layout()
        show(touches)
    }

    func show(_ touches: [Touch]) {
        self.touches = touches
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        while dots.count < touches.count { dots.append(makeDot()) }
        for (index, dot) in dots.enumerated() {
            dot.isHidden = index >= touches.count
            guard index < touches.count else { continue }
            dot.position = CGPoint(
                x: touches[index].x * bounds.width, y: touches[index].y * bounds.height)
        }
        CATransaction.commit()
    }

    private func makeDot() -> CALayer {
        let dot = CALayer()
        let diameter: CGFloat = style == .dot ? 24 : 20
        dot.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
        dot.cornerRadius = diameter / 2
        switch style {
        case .dot:
            dot.backgroundColor = NSColor.white.withAlphaComponent(0.85).cgColor
        case .ring:
            dot.backgroundColor = NSColor.white.withAlphaComponent(0.3).cgColor
            dot.borderColor = NSColor.white.cgColor
            dot.borderWidth = 2
        }
        layer?.addSublayer(dot)
        return dot
    }
}
