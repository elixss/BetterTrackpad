import AppKit

/// Farbiges Feld in der Menüleiste, solange etwas stumm ist. Ein Klick schaltet es wieder ein.
@MainActor
final class MuteIndicator: NSObject {
    private let symbol: String
    private let label: String
    private let color: NSColor
    private let unmute: () -> Void
    private var item: NSStatusItem?

    init(symbol: String, label: String, color: NSColor, unmute: @escaping () -> Void) {
        self.symbol = symbol
        self.label = label
        self.color = color
        self.unmute = unmute
    }

    /// `nil` blendet das Feld aus.
    func show(_ toolTip: String?) {
        guard let toolTip else {
            if let item { NSStatusBar.system.removeStatusItem(item) }
            item = nil
            return
        }
        let item = item ?? NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.item = item
        item.button?.image = image
        item.button?.toolTip = toolTip
        item.button?.target = self
        item.button?.action = #selector(clicked)
    }

    @objc private func clicked() {
        unmute()
    }

    /// Fertig eingefärbt, weil die Menüleiste einfarbige Symbole selbst umfärbt.
    private var image: NSImage {
        let configuration = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
            .applying(.init(paletteColors: [.white]))
        let glyph = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
        let color = color
        let image = NSImage(size: NSSize(width: 26, height: 18), flipped: false) { rect in
            color.setFill()
            NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6).fill()
            if let glyph {
                glyph.draw(in: NSRect(
                    x: rect.midX - glyph.size.width / 2, y: rect.midY - glyph.size.height / 2,
                    width: glyph.size.width, height: glyph.size.height))
            }
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = label
        return image
    }
}
