import AppKit
import GestureCore
import SwiftUI

/// Die drei Druckstufen, die macOS selbst unterscheidet.
struct ClickStages: Equatable {
    enum Stage: Int, CaseIterable { case rest, click, deepClick }

    private(set) var stage = Stage.rest
    /// Gerade aufliegender Druck, `nil` ohne Finger.
    private(set) var grams: Double?
    /// Bei wie viel Gramm eine Stufe zuletzt begann.
    private(set) var starts: [Stage: Double] = [:]
    /// Anteil bis zur nächsten Stufe, wie macOS ihn meldet.
    private var progress = 0.0

    /// Bevor der erste Klick gemessen ist, füllt sich der erste Balken bis hierhin.
    private static let typicalClick = 80.0

    mutating func touch(_ grams: Double?) { self.grams = grams }

    mutating func press(stage number: Int, progress: Double) {
        let next = Stage(rawValue: min(max(number, 0), 2)) ?? .rest
        if next.rawValue > stage.rawValue, let grams { starts[next] = grams }
        stage = next
        self.progress = progress
    }

    /// Wie voll der Balken einer Stufe ist.
    func fill(_ bar: Stage) -> Double {
        if bar.rawValue < stage.rawValue { return 1 }
        guard bar == stage else { return 0 }
        // Beim bloßen Auflegen meldet macOS nichts, da zählen die Gramm.
        let resting = (grams ?? 0) / (starts[.click] ?? Self.typicalClick)
        return min(max(bar == .rest ? max(progress, resting) : progress, 0), 1)
    }
}

/// Probierfläche: ein Balken je Klickstufe.
struct PressureTester: View {
    var feed: TouchFeed
    var showsGrams: Bool
    @State private var stages = ClickStages()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Try the Click Stages").font(.headline)
            Text("Keep the pointer here and press harder and harder.")
                .font(.callout).foregroundStyle(.subdued)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(ClickStages.Stage.allCases, id: \.self) { stage in
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(title(stage)).fontWeight(stages.stage == stage && stages.grams != nil ? .bold : .regular)
                        Spacer()
                        if showsGrams {
                            Text(verbatim: value(stage)).monospacedDigit().foregroundStyle(.subdued)
                        }
                    }
                    Capsule().fill(.white.opacity(0.15))
                        .overlay(alignment: .leading) {
                            GeometryReader { proxy in
                                Rectangle()
                                    .fill(Color(nsColor: PressureMeter.colors[stage.rawValue]))
                                    .frame(width: proxy.size.width * stages.fill(stage))
                            }
                        }
                        .clipShape(Capsule())
                        .frame(height: 10)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(14)
        .background {
            PressureCatcher(
                feed: feed, onTouch: { pressure in
                    // Ohne Gramm genügt es zu wissen, dass ein Finger aufliegt.
                    stages.touch(showsGrams ? pressure : pressure.map { _ in 1000 })
                },
                onPress: { stages.press(stage: $0, progress: $1) })
        }
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        // Sonst käme beim Drücken eine Geste dazwischen.
        .onHover { MultitouchMonitor.shared.setSuspendsGestures($0, for: .tester) }
        .onDisappear { MultitouchMonitor.shared.setSuspendsGestures(false, for: .tester) }
    }

    private func title(_ stage: ClickStages.Stage) -> LocalizedStringKey {
        switch stage {
        case .rest: return "Rest"
        case .click: return "First Click"
        case .deepClick: return "Second Click"
        }
    }

    /// Beim Auflegen der jetzige Druck, sonst wo der Klick kam.
    private func value(_ stage: ClickStages.Stage) -> String {
        let grams = stage == .rest ? stages.grams : stages.starts[stage]
        return grams.map { "\(Int($0)) g" } ?? "–"
    }
}

private struct PressureCatcher: NSViewRepresentable {
    var feed: TouchFeed
    var onTouch: (Double?) -> Void
    var onPress: (Int, Double) -> Void

    func makeNSView(context: Context) -> PressureCatcherView {
        let view = PressureCatcherView()
        // Ohne diese Angabe gäbe es den zweiten Klick nur je nach Systemeinstellung.
        view.pressureConfiguration = NSPressureConfiguration(pressureBehavior: .primaryDeepClick)
        view.onPress = onPress
        view.onTouch = onTouch
        feed.add(view)
        return view
    }

    func updateNSView(_ view: PressureCatcherView, context: Context) { view.onTouch = onTouch }
}

final class PressureCatcherView: NSView, TouchDisplay {
    var onTouch: ((Double?) -> Void)?
    var onPress: ((Int, Double) -> Void)?
    private var last: Double?

    /// Drücken soll hier nicht das Fenster verschieben.
    override var mouseDownCanMoveWindow: Bool { false }

    func show(_ touches: [Touch]) {
        let grams = touches.map(\.weight).max()
        guard grams != last else { return }
        last = grams
        // Nicht sofort: `feed.add` ruft das hier auf, während SwiftUI noch aufbaut.
        DispatchQueue.main.async { [weak self] in self?.onTouch?(grams) }
    }

    override func pressureChange(with event: NSEvent) {
        onPress?(event.stage, Double(event.pressure))
    }

    /// Annehmen, damit auch die Druckwerte hier ankommen.
    override func mouseDown(with event: NSEvent) {}

    override func mouseUp(with event: NSEvent) { onPress?(0, 0) }
}
