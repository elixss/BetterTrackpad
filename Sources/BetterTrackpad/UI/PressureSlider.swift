import AppKit
import GestureCore
import SwiftUI

/// Der allgemeine Druckpunkt mit dem echten Druck darunter als Vorschau.
struct PressureSlider: View {
    @ObservedObject var settings: AppSettings
    var feed: TouchFeed

    var body: some View {
        HStack(spacing: 10) {
            VStack(spacing: 4) {
                Slider(
                    value: Binding(
                        get: { settings.data.minimumPressure },
                        set: { settings.data.minimumPressure = ($0 / 5).rounded() * 5 }),
                    in: AppSettings.pressures
                ) {
                    Text("Pressure")
                }
                .labelsHidden()
                .accessibilityValue(Text(verbatim: Self.text(settings.data.minimumPressure)))
                PressureMeter(feed: feed, thresholds: [settings.data.minimumPressure])
                    .frame(height: PressureMeter.height)
                    // So steht die Marke genau unter dem Knopf des Reglers.
                    .padding(.horizontal, 10)
            }
            Text(verbatim: Self.text(settings.data.minimumPressure))
                .monospacedDigit().frame(width: 48, alignment: .trailing)
        }
    }

    static func text(_ pressure: Double) -> String {
        pressure > 0 ? "\(Int(pressure)) g" : String(localized: "Off")
    }
}

/// Balken mit dem Druck des stärksten Fingers. Die Farbe zeigt, welche Stufe er erreicht;
/// orange heißt, dass der Druck noch nicht reicht.
struct PressureMeter: NSViewRepresentable {
    static let height: CGFloat = 8

    /// Farben der Stufen, auch neben ihren Reglern.
    static let colors: [NSColor] = [.systemGreen, .systemCyan, .systemPurple]

    var feed: TouchFeed
    /// Aufsteigend, eine Schwelle je Stufe.
    var thresholds: [Double]
    var maximum = AppSettings.pressures.upperBound
    /// Aus, wenn eigene Griffe auf den Schwellen sitzen.
    var showsMarks = true

    func makeNSView(context: Context) -> PressureMeterView {
        let view = PressureMeterView()
        feed.add(view)
        return view
    }

    func updateNSView(_ view: PressureMeterView, context: Context) {
        view.showsMarks = showsMarks
        view.update(thresholds: thresholds, maximum: maximum)
    }
}

final class PressureMeterView: NSView, TouchDisplay {
    /// So lange bleibt der Höchstwert stehen, damit man ihn nach dem Abheben ablesen kann.
    private static let peakDuration = 3.0

    private var thresholds: [Double] = []
    private var maximum = AppSettings.pressures.upperBound
    var showsMarks = true
    private var pressure: Double?
    private var peak = 0.0
    private var peakReset: Timer?
    private let track = CALayer()
    private let fill = CALayer()
    private let peakMark = CALayer()
    private var marks: [CALayer] = []

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        track.backgroundColor = NSColor.white.withAlphaComponent(0.15).cgColor
        track.masksToBounds = true
        peakMark.backgroundColor = NSColor.white.withAlphaComponent(0.6).cgColor
        track.addSublayer(fill)
        track.addSublayer(peakMark)
        layer?.addSublayer(track)
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) wird nicht benutzt") }

    func update(thresholds: [Double], maximum: Double) {
        guard thresholds != self.thresholds || maximum != self.maximum else { return }
        self.thresholds = thresholds
        self.maximum = maximum
        while marks.count < thresholds.count {
            let mark = CALayer()
            mark.backgroundColor = NSColor.white.cgColor
            mark.cornerRadius = 1.5
            layer?.addSublayer(mark)
            marks.append(mark)
        }
        redraw()
    }

    override func layout() {
        super.layout()
        redraw()
    }

    func show(_ touches: [Touch]) {
        let next = touches.map(\.weight).max()
        guard next != pressure else { return }
        pressure = next
        if let next, next >= peak {
            peak = next
            peakReset?.invalidate()
            peakReset = Timer.scheduledTimer(withTimeInterval: Self.peakDuration, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.peak = self.pressure ?? 0
                    self.redraw()
                }
            }
        }
        redraw()
    }

    private func redraw() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let bar = bounds.insetBy(dx: 0, dy: 1)
        track.frame = bar
        track.cornerRadius = bar.height / 2
        let level = thresholds.prefix { $0 <= pressure ?? 0 }.count
        let color = level > 0 ? PressureMeter.colors[min(level, PressureMeter.colors.count) - 1] : .systemOrange
        fill.backgroundColor = color.cgColor
        fill.frame = CGRect(x: 0, y: 0, width: x(pressure ?? 0), height: bar.height)
        peakMark.isHidden = peak <= 0
        peakMark.frame = CGRect(x: max(x(peak) - 2, 0), y: 0, width: 2, height: bar.height)
        for (index, mark) in marks.enumerated() {
            let threshold = thresholds.indices.contains(index) ? thresholds[index] : 0
            mark.isHidden = threshold <= 0 || !showsMarks
            mark.frame = CGRect(x: x(threshold) - 1.5, y: 0, width: 3, height: bounds.height)
        }
        CATransaction.commit()
    }

    private func x(_ pressure: Double) -> CGFloat {
        min(pressure / maximum, 1) * bounds.width
    }
}
