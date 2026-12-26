import AppKit
import GestureCore
import SwiftUI

@MainActor
final class PresetChooserModel: ObservableObject {
    @Published var presets: [GridPreset] = []
    @Published var highlighted: Int?
    @Published var isVisible = false
    var activeID = ""
    var shortcuts: [String: KeyShortcut] = [:]
    var transparency = GlassTransparency.standard
    let feed = TouchFeed()

    var grid: ChoiceGrid { ChoiceGrid(count: presets.count) }
}

/// Die Auswahl der Presets. Während der Geste folgt sie dem Finger, danach lässt sie sich
/// wie ein normales Fenster mit Maus und Tastatur bedienen.
@MainActor
final class PresetChooser {
    static let tile = CGSize(width: 150, height: 112)
    static let padding: CGFloat = 10
    /// Platz für Schatten und Leuchten.
    static let margin: CGFloat = 40

    var onChoose: ((GridPreset) -> Void)?
    private let model = PresetChooserModel()
    private var panel: OverlayPanel?
    private var clickMonitor: Any?

    /// Folgt erst einmal nur dem Finger, siehe `makeInteractive`.
    func show(_ data: SettingsData) {
        tearDown()
        model.presets = data.allPresets.map {
            // Zeigt auch ungespeicherte Änderungen.
            GridPreset(id: $0.id, name: $0.name, layout: data.layout(of: $0))
        }
        model.activeID = data.preset.id
        model.shortcuts = data.presetShortcuts
        model.transparency = data.transparency
        model.highlighted = nil
        model.isVisible = false
        model.feed.send([])

        let area = OverlayPanel.screenArea
        let size = CGSize(
            width: CGFloat(model.grid.columns) * Self.tile.width + 2 * Self.padding,
            height: CGFloat(model.grid.rows) * Self.tile.height + 2 * Self.padding)
        // Bei sehr vielen Presets verkleinern, statt über den Bildschirm hinauszuragen.
        let scale = min(1, (area.height - 160) / size.height, (area.width - 80) / size.width)
        let frame = NSRect(
            x: area.midX - size.width * scale / 2 - Self.margin, y: area.minY + 80 - Self.margin,
            width: size.width * scale + 2 * Self.margin, height: size.height * scale + 2 * Self.margin)
        let panel = OverlayPanel(frame: frame, content: PresetChooserView(
            model: model, scale: scale, choose: { [weak self] in self?.choose($0) }))
        panel.onKey = { [weak self] in self?.handleKey($0) ?? false }
        panel.orderFrontRegardless()
        self.panel = panel
        withAnimation(.spring(duration: 0.3, bounce: 0.3)) { model.isVisible = true }
    }

    func showTouches(_ touches: [Touch]) { model.feed.send(touches) }

    func highlight(_ index: Int?) {
        withAnimation(.spring(duration: 0.2)) { model.highlighted = index }
    }

    func preset(at index: Int) -> GridPreset? {
        model.presets.indices.contains(index) ? model.presets[index] : nil
    }

    /// Bleibt offen, bis etwas gewählt, daneben geklickt oder Esc gedrückt wird.
    func makeInteractive() {
        guard let panel, clickMonitor == nil else { return }
        model.feed.send([])
        panel.ignoresMouseEvents = false
        panel.isMovableByWindowBackground = true
        panel.makeKeyAndOrderFront(nil)
        clickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
    }

    func close() {
        guard let closing = panel else { return }
        removeMonitor()
        panel = nil
        closing.ignoresMouseEvents = true
        withAnimation(.easeIn(duration: 0.12)) { model.isVisible = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { closing.orderOut(nil) }
    }

    private func tearDown() {
        removeMonitor()
        panel?.orderOut(nil)
        panel = nil
    }

    private func removeMonitor() {
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
    }

    private func choose(_ index: Int) {
        guard panel != nil, let preset = preset(at: index) else { return }
        close()
        onChoose?(preset)
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        let count = model.presets.count
        let active = model.presets.firstIndex { $0.id == model.activeID } ?? 0
        func move(_ offset: Int) {
            let next = model.highlighted.map { $0 + offset } ?? active
            if (0..<count).contains(next) { highlight(next) }
        }
        switch event.keyCode {
        case 53: close()
        case 36, 76, 49: if let index = model.highlighted { choose(index) }
        case 123: move(-1)
        case 124: move(1)
        case 125: move(model.grid.columns)
        case 126: move(-model.grid.columns)
        default: return false
        }
        return true
    }
}

struct PresetChooserView: View {
    @ObservedObject var model: PresetChooserModel
    var scale: CGFloat = 1
    var choose: (Int) -> Void

    var body: some View {
        let (columns, rows) = (model.grid.columns, model.grid.rows)
        VStack(spacing: 0) {
            ForEach(0..<rows, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<columns, id: \.self) { column in
                        let index = row * columns + column
                        Group {
                            if index < model.presets.count { tile(index) } else { Color.clear }
                        }
                        .frame(width: PresetChooser.tile.width, height: PresetChooser.tile.height)
                    }
                }
            }
        }
        .overlay { TouchDots(feed: model.feed, style: .ring) }
        .padding(PresetChooser.padding)
        .floatingGlass(cornerRadius: 28)
        .scaleEffect(scale * (model.isVisible ? 1 : 0.85))
        .opacity(model.isVisible ? 1 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(.white)
        .environment(\.glassTransparency, model.transparency)
    }

    private func tile(_ index: Int) -> some View {
        let preset = model.presets[index]
        let isHighlighted = model.highlighted == index
        let isActive = preset.id == model.activeID
        return Button { choose(index) } label: {
            VStack(spacing: 5) {
                GridThumbnail(layout: preset.layout)
                HStack(spacing: 4) {
                    if isActive { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)) }
                    Text(preset.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    if let shortcut = model.shortcuts[preset.id] {
                        Text(verbatim: shortcut.localizedLabel)
                            .font(.system(size: 11, weight: .medium)).opacity(0.7)
                            .fixedSize()
                    }
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if isHighlighted { SelectionLens(cornerRadius: 18).padding(2) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { if $0 { model.highlighted = index } }
        .accessibilityLabel(preset.name)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}
