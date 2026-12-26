import AppKit
import GestureCore
import SwiftUI

/// Alles, was das Popup über den Druck wissen muss.
struct GridPress {
    var mode = PressureMode.off
    var startsWithClick = false
    var level = 0
    /// Schwellen je Feld. Leer, wenn das Trackpad keinen Druck misst.
    var thresholds: [UUID: [Double]] = [:]
    /// Gesetzt, wenn alle Aktionen zur Wahl stehen und nur die passenden gelten.
    var presetName: String?

    /// Für den Balken: die Grenzen des gewählten Felds, sonst ab wann irgendein Feld die
    /// nächste Stufe erreicht.
    func marks(for selected: UUID?, in layout: GridLayout) -> [Double] {
        if let selected, let own = thresholds[selected] { return own }
        let all = layout.fields.filter { $0.function == .action }.compactMap { thresholds[$0.id] }
        return (0..<(all.map(\.count).max() ?? 0)).compactMap { stage in
            all.compactMap { $0.indices.contains(stage) ? $0[stage] : nil }.min()
        }
    }
}

@MainActor
final class HUDModel: ObservableObject {
    struct Hold: Equatable {
        /// Unterscheidet zwei gleich lange nacheinander.
        var id = UUID()
        var duration: Double
        /// Gesetzt bei einem Feld, das sich nicht direkt wählen lässt. Sonst gilt das gewählte.
        var field: UUID?
    }

    enum Content {
        case level(SliderFunction, Double)
        case seek(title: String?, position: Double, duration: Double)
        case skip(steps: Int)
        case timer(hours: Int, minutes: Int)
        case grid(GridLayout, TrackpadSize, selected: UUID?, press: GridPress)
        case preset(String, GridLayout, TrackpadSize)
        case notice(symbol: String, text: String)
    }

    @Published var content: Content?
    @Published var isVisible = false
    /// Läuft, solange weiteres Halten die gewählte Aktion auslöst.
    @Published var hold: Hold?
    @Published var isConfirming = false
    @Published var transparency = GlassTransparency.standard
    /// Wo der Finger gerade liegt, für das Abbild des Trackpads.
    let feed = TouchFeed()
}

/// Einblendung am unteren Bildschirmrand. Fängt keine Klicks und nie den Fokus.
@MainActor
final class HUDController {
    private let model = HUDModel()
    private var panel: NSPanel?
    private var generation = 0

    func setTransparency(_ value: Double) { model.transparency = value }
    func showLevel(_ function: SliderFunction, _ value: Double) { show(.level(function, value)) }
    func showSkip(steps: Int) { show(.skip(steps: steps)) }
    func showTimer(hours: Int, minutes: Int) { show(.timer(hours: hours, minutes: minutes)) }
    func showNotice(symbol: String, text: String) { show(.notice(symbol: symbol, text: text)) }

    func showSeek(title: String?, position: Double, duration: Double) {
        show(.seek(title: title, position: position, duration: duration))
    }

    func showGrid(
        _ layout: GridLayout, size: TrackpadSize, selected: UUID?, press: GridPress = GridPress()
    ) {
        model.feed.send([])
        show(.grid(layout, size, selected: selected, press: press))
    }

    func showTouches(_ touches: [Touch]) { model.feed.send(touches) }

    func showPreset(_ name: String, _ layout: GridLayout, size: TrackpadSize) {
        model.feed.send([])
        show(.preset(name, layout, size))
    }

    /// `nil` heißt: Loslassen tut nichts.
    func selectField(_ id: UUID?) {
        guard case .grid(let layout, let size, _, let press)? = model.content else { return }
        withAnimation(.spring(duration: 0.22, bounce: 0.3)) {
            model.content = .grid(layout, size, selected: id, press: press)
        }
    }

    func pressField(level: Int) {
        guard case .grid(let layout, let size, let selected, var press)? = model.content else { return }
        press.level = level
        withAnimation(.spring(duration: 0.22, bounce: 0.3)) {
            model.content = .grid(layout, size, selected: selected, press: press)
        }
    }

    /// `nil`: Nur Abheben zählt.
    func showHold(_ duration: Double?) { model.hold = duration.map { HUDModel.Hold(duration: $0) } }

    /// Der Finger wartet auf einem Feld, das sich nicht direkt wählen lässt.
    func showPending(_ field: UUID?, for duration: Double) {
        withAnimation(.easeOut(duration: 0.15)) {
            model.hold = field.map { HUDModel.Hold(duration: duration, field: $0) }
        }
    }

    func confirm() {
        withAnimation(.spring(duration: 0.15)) { model.isConfirming = true }
        hide(after: 0.06)
    }

    func hide(after delay: Double) {
        generation += 1
        let current = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [self] in
            guard generation == current else { return }
            withAnimation(.easeIn(duration: 0.12)) { model.isVisible = false }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [self] in
                guard generation == current else { return }
                // Fenster ganz freigeben: Im Leerlauf soll nichts gerendert werden.
                panel?.orderOut(nil)
                panel = nil
                model.content = nil
            }
        }
    }

    private func show(_ content: HUDModel.Content) {
        generation += 1
        model.isConfirming = false
        model.hold = nil
        model.content = content
        if panel == nil {
            model.isVisible = false
            panel = makePanel()
            panel?.orderFrontRegardless()
        }
        if !model.isVisible {
            withAnimation(.spring(duration: 0.3, bounce: 0.35)) { model.isVisible = true }
        }
    }

    private func makePanel() -> NSPanel {
        let area = OverlayPanel.screenArea
        let size = NSSize(width: min(area.width, 1000), height: 340)
        let frame = NSRect(
            x: area.midX - size.width / 2, y: area.minY + 20, width: size.width, height: size.height)

        return OverlayPanel(frame: frame, content: HUDView(model: model))
    }
}
