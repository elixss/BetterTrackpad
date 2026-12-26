import AppKit
import SwiftUI

// Liquid Glass nach Apples Vorgaben: Glas nur für schwebende Flächen und Bedienelemente,
// der Fensterhintergrund ist ein normales Material, und Glas liegt nie auf Glas.
// Vor macOS 26 ersetzen Materialien das Glas.

/// Wie viel vom Hintergrund durchscheint, einstellbar in den Einstellungen.
enum GlassTransparency {
    static let standard = 0.25
    /// Mehr nie, sonst leidet die Lesbarkeit.
    static let maximum = 0.5
}

private struct GlassTransparencyKey: EnvironmentKey {
    static let defaultValue = GlassTransparency.standard
}

extension EnvironmentValues {
    var glassTransparency: Double {
        get { self[GlassTransparencyKey.self] }
        set { self[GlassTransparencyKey.self] = newValue }
    }
}

extension ShapeStyle where Self == Color {
    /// Nebentext. Das `secondary` des Systems ist auf farbigem Glas zu blass.
    static var subdued: Color { .white.opacity(0.74) }
}

/// Dunkle Schicht, die die Transparenz festlegt. Pures Glas lässt gut 60 % durch, und seine
/// eigene Tönung ändert daran nichts: Das System passt sie an den Hintergrund an.
private struct Shade: View {
    @Environment(\.glassTransparency) private var transparency

    var body: some View {
        Color(white: 0.11).opacity(1 - min(max(transparency, 0), GlassTransparency.maximum))
    }
}

/// Lichtkante wie an echtem Glas: oben hell, zur Mitte hin fast weg, unten ein Reflex.
private struct Rim<S: InsettableShape>: View {
    var shape: S
    var strength = 1.0

    var body: some View {
        shape.strokeBorder(
            LinearGradient(
                stops: [
                    .init(color: .white.opacity(0.42 * strength), location: 0),
                    .init(color: .white.opacity(0.08 * strength), location: 0.45),
                    .init(color: .white.opacity(0.2 * strength), location: 1),
                ],
                startPoint: .topLeading, endPoint: .bottomTrailing))
        .allowsHitTesting(false)
    }
}

extension View {
    @ViewBuilder
    fileprivate func glass<S: Shape>(in shape: S, interactive: Bool = false) -> some View {
        if #available(macOS 26.0, *) {
            glassEffect(.regular.interactive(interactive), in: shape)
        } else {
            background(.ultraThinMaterial, in: shape)
        }
    }

    /// Popup, das frei über dem Schreibtisch schwebt.
    func floatingGlass(cornerRadius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return background { Shade().clipShape(shape) }
            .overlay { Rim(shape: shape) }
            .glass(in: shape)
    }

    /// Karte im Fenster. Bedienelemente darauf bekommen kein eigenes Glas.
    func card(cornerRadius: CGFloat = 24) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return background(.black.opacity(0.16), in: shape)
            .overlay { Rim(shape: shape, strength: 0.7) }
            .glass(in: shape)
    }

    /// Farbiges Bedienelement aus Glas, das auf Zeiger und Klick reagiert.
    ///
    /// Die Farbe liegt als eigene Schicht im Glas. Dessen Tönung verblasst zu Grau, sobald
    /// das Fenster nicht im Vordergrund ist.
    func glassControl<S: InsettableShape>(_ shape: S, tint: Color, isSelected: Bool) -> some View {
        background(
            LinearGradient(
                colors: [
                    tint.opacity(isSelected ? 0.62 : 0.26), tint.opacity(isSelected ? 0.34 : 0.1),
                ],
                startPoint: .top, endPoint: .bottom),
            in: shape)
        .overlay { Rim(shape: shape, strength: isSelected ? 1.6 : 0.8) }
        .overlay {
            shape.strokeBorder(tint.opacity(isSelected ? 0.9 : 0.3), lineWidth: isSelected ? 1.5 : 1)
                .allowsHitTesting(false)
        }
        .glass(in: shape, interactive: true)
        .shadow(color: tint.opacity(isSelected ? 0.55 : 0), radius: 14)
        .contentShape(shape)
    }

    /// Knopf direkt auf dem Fensterhintergrund.
    @ViewBuilder
    func glassButton(prominent: Bool = false) -> some View {
        if #available(macOS 26.0, *) {
            if prominent { buttonStyle(.glassProminent) } else { buttonStyle(.glass) }
        } else {
            cardButton(prominent: prominent)
        }
    }

    /// Knopf auf einer Karte, die selbst schon aus Glas ist.
    @ViewBuilder
    func cardButton(prominent: Bool = false) -> some View {
        if prominent {
            buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
        } else {
            buttonStyle(.bordered).buttonBorderShape(.capsule)
        }
    }
}

/// Fasst benachbarte Glasflächen zusammen: Sie werden gemeinsam gezeichnet und fließen
/// ineinander, wenn sie sich näher als `spacing` kommen.
struct GlassGroup<Content: View>: View {
    var spacing: CGFloat
    @ViewBuilder var content: Content

    var body: some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
    }
}

/// Großes Symbol auf einer farbigen Glaskachel.
struct GlassBadge: View {
    var symbol: String
    var tint: Color
    var size: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
        Image(systemName: symbol)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(
                LinearGradient(
                    colors: [tint.opacity(0.85), tint.opacity(0.45)],
                    startPoint: .top, endPoint: .bottom),
                in: shape)
            .overlay { Rim(shape: shape, strength: 1.5) }
            .glass(in: shape)
            .shadow(color: tint.opacity(0.45), radius: size * 0.25)
            .accessibilityHidden(true)
    }
}

/// Fensterhintergrund: weichgezeichneter Schreibtisch und ein Hauch der Randfarben,
/// damit das Glas darüber etwas zu brechen hat.
struct WindowBackdrop: View {
    var body: some View {
        ZStack {
            BlurBackdrop()
            Group {
                Shade()
                glow(Color(red: 1, green: 0.48, blue: 0.2), .topLeading)
                glow(Color(red: 0.25, green: 0.88, blue: 0.82), .topTrailing)
                glow(Color(red: 0.45, green: 0.4, blue: 1), .bottom)
            }
            .allowsHitTesting(false)
            // Zuoberst, aber hinter allen Bedienelementen.
            WindowDragArea()
        }
        .accessibilityHidden(true)
    }

    private func glow(_ color: Color, _ edge: UnitPoint) -> some View {
        RadialGradient(
            colors: [color.opacity(0.12), .clear], center: edge, startRadius: 0, endRadius: 480)
    }
}

/// Verschiebt das Fenster, wenn man den Hintergrund greift.
private struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> DragView { DragView() }

    func updateNSView(_ view: DragView, context: Context) {}

    final class DragView: NSView {
        // Auch, wenn gerade eine andere App vorn ist.
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override var mouseDownCanMoveWindow: Bool { false }
        override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
    }
}

private struct BlurBackdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
