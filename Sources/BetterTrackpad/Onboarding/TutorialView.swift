import GestureCore
import SwiftUI

/// Eine Übung: links das Trackpad mit den echten Fingern, rechts die Schritte.
struct TutorialView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var model: OnboardingModel
    @ObservedObject var system: SettingsModel

    var body: some View {
        if let progress = model.progress {
            exercise(progress)
        } else {
            VStack(spacing: 10) {
                Image(systemName: "circle.slash").font(.system(size: 40))
                Text("Nothing to Practice").font(.title2.bold())
                Text("This preset has no fields yet. Add some, then repeat the tutorial.")
                    .foregroundStyle(.subdued)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 380)
            }
        }
    }

    private func exercise(_ progress: TutorialProgress) -> some View {
        VStack(spacing: 22) {
            VStack(spacing: 6) {
                Text("Exercise \(model.lessonIndex + 1) of \(model.lessons.count) · \(modeTitle)")
                    .font(.callout.weight(.medium)).foregroundStyle(.subdued)
                Label(progress.lesson.title(settings.data), systemImage: progress.lesson.symbol(settings.data))
                    .font(.largeTitle.bold())
                Text("The picture shows your trackpad from above. The white dot is your finger.")
                    .foregroundStyle(.subdued)
            }
            HStack(alignment: .top, spacing: 20) {
                VStack(spacing: 12) {
                    trackpad(progress)
                    if needsPressure(progress.lesson) {
                        let thresholds = progress.lesson.thresholds(settings)
                        PressureMeter(
                            feed: system.feed, thresholds: thresholds,
                            maximum: thresholds.count > 1
                                ? GridField.maximumLevelPressure : AppSettings.pressures.upperBound)
                            .frame(height: PressureMeter.height)
                    }
                }
                .frame(width: 410)
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(Array(steps(for: progress).enumerated()), id: \.offset) { index, step in
                        row(index + 1, step)
                    }
                    message(progress)
                }
                .padding(18)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .card()
            }
            .fixedSize(horizontal: false, vertical: true)
            Text("Just watch, or try it yourself. Nothing on your Mac changes.")
                .font(.callout).foregroundStyle(.subdued)
        }
    }

    private func needsPressure(_ lesson: TutorialLesson) -> Bool {
        lesson.thresholds(settings).first ?? 0 > 0 || settings.pressureMode != .off && lesson.startsPressed(settings.data)
    }

    private var modeTitle: String {
        settings.data.activation == .key ? String(localized: "Hold Key") : String(localized: "Rest Finger")
    }

    // MARK: - Trackpad

    private func trackpad(_ progress: TutorialProgress) -> some View {
        let size = MultitouchMonitor.shared.trackpadSize
        let fields = settings.data.grid.fields
        let zone = progress.lesson.zone
        return GridBoard(
            layout: settings.data.grid, size: size, feed: system.feed,
            selection: fields.indices.contains(zone) ? fields[zone].id : nil,
            showsLevels: settings.pressureMode != .off, startsWithClick: settings.data.startsWithClick)
        .overlay {
            // Vorführen, bis selbst ein Finger aufliegt.
            if !system.isTouching, progress.phase != .done {
                GestureDemo(lesson: progress.lesson, size: size, data: settings.data)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: - Schritte

    private struct Step {
        var text: String
        var isDone: Bool
    }

    private func steps(for progress: TutorialProgress) -> [Step] {
        let (phase, lesson) = (progress.phase, progress.lesson)
        let rest = lesson.restInstruction(clicks: settings.data.haptics, presses: settings.needsPressure || needsPressure(lesson))
        guard settings.data.activation == .key else {
            return [
                Step(text: rest, isDone: phase >= .started),
                lesson.movement.map { Step(text: $0, isDone: phase >= .moved) },
                Step(text: String(localized: "Lift your finger"), isDone: phase == .done),
            ].compactMap { $0 }
        }
        let keys = ModifierKey.allCases.filter(settings.data.modifiers.contains).map(\.title)
        return [
            Step(text: String(localized: "Hold \(keys.joined(separator: " + "))"),
                 isDone: model.isKeyHeld || phase >= .started),
            // Beim Timer muss der Finger auch mit Taste still liegen.
            Step(text: lesson.touchInstruction(presses: settings.needsPressure || needsPressure(lesson)) ?? rest, isDone: phase >= .started),
            lesson.movement.map { Step(text: $0, isDone: phase >= .moved) },
            Step(text: String(localized: "Lift your finger, then release the key"), isDone: phase == .done),
        ].compactMap { $0 }
    }

    private func row(_ number: Int, _ step: Step) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: step.isDone ? "checkmark.circle.fill" : "\(number).circle")
                .font(.title3)
                .foregroundStyle(step.isDone ? .green : .white.opacity(0.7))
            Text(step.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(step.isDone ? Text("Done") : Text(verbatim: ""))
    }

    @ViewBuilder
    private func message(_ progress: TutorialProgress) -> some View {
        if !system.hasTrackpad {
            note("No trackpad found. Connect one, or skip the exercises.", "exclamationmark.triangle.fill", .orange)
        } else if progress.phase == .done {
            note("Well done!", "hands.clap.fill", .green)
        } else if let mistake = progress.mistake {
            note(progress.lesson.advice(for: mistake), "arrow.counterclockwise", .orange)
        }
    }

    private func note(_ text: LocalizedStringKey, _ symbol: String, _ tint: Color) -> some View {
        Label(text, systemImage: symbol)
            .font(.callout.weight(.medium))
            .foregroundStyle(tint)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Texte

private extension TutorialLesson {
    @MainActor
    private func field(_ data: SettingsData) -> GridField? {
        let fields = data.grid.fields
        return fields.indices.contains(zone) ? fields[zone] : nil
    }

    /// Auf dem Feld liegt beim bloßen Auflegen nichts.
    @MainActor
    func startsPressed(_ data: SettingsData) -> Bool { field(data)?.emptyStages.contains(0) ?? false }

    @MainActor
    func thresholds(_ settings: AppSettings) -> [Double] {
        field(settings.data).map(settings.thresholds) ?? []
    }

    @MainActor
    func title(_ data: SettingsData) -> String {
        guard let field = field(data) else { return "" }
        return goal == .action ? String(localized: "Run “\(field.title)”") : field.title
    }

    @MainActor
    func symbol(_ data: SettingsData) -> String {
        guard let field = field(data) else { return "circle.slash" }
        // „app.fill“ wäre nur ein weißes Quadrat.
        guard field.function == .action, field.mainAction.kind != .openApp else { return field.function.symbol }
        return field.mainAction.kind.symbol
    }

    // Überall ganze Sätze, denn Satzteile lassen sich nicht sauber übersetzen.

    /// `nil`, wenn der Finger auch mit gehaltener Taste erst still liegen muss.
    func touchInstruction(presses: Bool) -> String? {
        guard goal != .timer else { return nil }
        return presses
            ? String(localized: "Press the highlighted field with one finger")
            : String(localized: "Touch the highlighted field with one finger")
    }

    func restInstruction(clicks: Bool, presses: Bool) -> String {
        guard !presses else {
            return clicks
                ? String(localized: "Press the highlighted field with one finger until it clicks")
                : String(localized: "Press the highlighted field with one finger for a moment")
        }
        return clicks
            ? String(localized: "Rest one finger on the highlighted field until it clicks")
            : String(localized: "Rest one finger on the highlighted field for a moment")
    }

    /// `nil` bei Aktionen: Dort genügt Abheben.
    var movement: String? {
        switch goal {
        case .action: return nil
        case .slider(.volume, let isHorizontal):
            return isHorizontal
                ? String(localized: "Slide left or right to change the volume")
                : String(localized: "Slide up or down to change the volume")
        case .slider(.brightness, let isHorizontal):
            return isHorizontal
                ? String(localized: "Slide left or right to change the brightness")
                : String(localized: "Slide up or down to change the brightness")
        case .slider(_, let isHorizontal):
            return isHorizontal
                ? String(localized: "Slide left or right to skip")
                : String(localized: "Slide up or down to skip")
        case .timer: return String(localized: "Slide up for hours, right for minutes")
        }
    }

    func advice(for mistake: TutorialProgress.Mistake) -> LocalizedStringKey {
        if mistake == .otherZone { return "That was a different spot. Use the highlighted one." }
        switch goal {
        case .action: return "Nothing was selected. Lift while a function is highlighted."
        case .slider: return "Almost. Slide a bit further before you lift."
        case .timer: return "Almost. Set at least 5 minutes, using one finger."
        }
    }
}

// MARK: - Vorführung

/// Ein Finger, der die Geste in Schleife vormacht.
private struct GestureDemo: View {
    var lesson: TutorialLesson
    var size: TrackpadSize
    var data: SettingsData
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var activeState

    private static let duration = 3.0

    var body: some View {
        GeometryReader { proxy in
            let (start, end) = path(in: proxy.size)
            ZStack {
                Path { path in
                    path.move(to: start)
                    path.addLine(to: end)
                }
                .stroke(.white.opacity(0.35), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                if reduceMotion {
                    finger(at: start, opacity: 0.9, ring: 0)
                } else {
                    // Im Hintergrund steht die Vorführung still.
                    TimelineView(.animation(paused: activeState == .inactive)) { context in
                        let time = context.date.timeIntervalSinceReferenceDate
                            .truncatingRemainder(dividingBy: Self.duration) / Self.duration
                        let way = Self.smooth(time, from: 0.32, to: 0.76)
                        finger(
                            at: CGPoint(
                                x: start.x + (end.x - start.x) * way,
                                y: start.y + (end.y - start.y) * way),
                            opacity: Self.smooth(time, from: 0, to: 0.1)
                                * (1 - Self.smooth(time, from: 0.84, to: 0.94)),
                            // Der Ring steht für das Klicken nach dem Ruhen.
                            ring: Self.smooth(time, from: 0.18, to: 0.36))
                    }
                }
            }
        }
    }

    private func finger(at point: CGPoint, opacity: Double, ring: Double) -> some View {
        ZStack {
            Circle()
                .strokeBorder(.white, lineWidth: 2)
                .frame(width: 24 + 30 * ring, height: 24 + 30 * ring)
                .opacity(ring > 0 ? 1 - ring : 0)
            Circle().fill(.white.opacity(0.9)).frame(width: 24, height: 24)
                .shadow(color: .black.opacity(0.5), radius: 5)
        }
        .opacity(opacity)
        .position(point)
    }

    private func path(in frame: CGSize) -> (CGPoint, CGPoint) {
        let (width, height) = (frame.width, frame.height)
        let fields = data.grid.fields
        guard fields.indices.contains(lesson.zone) else { return (.zero, .zero) }
        let area = GridMetrics(layout: data.grid, size: frame).frame(of: fields[lesson.zone].area)
        let middle = CGPoint(x: area.midX, y: area.midY)
        // Die Bewegung darf das Feld verlassen, muss aber auf dem Trackpad bleiben.
        func inside(_ point: CGPoint) -> CGPoint {
            CGPoint(x: min(max(point.x, 20), width - 20), y: min(max(point.y, 20), height - 20))
        }
        switch lesson.goal {
        case .slider(_, isHorizontal: true):
            return (inside(CGPoint(x: middle.x - 60, y: middle.y)), inside(CGPoint(x: middle.x + 60, y: middle.y)))
        case .slider:
            return (inside(CGPoint(x: middle.x, y: middle.y + 50)), inside(CGPoint(x: middle.x, y: middle.y - 50)))
        case .timer:
            return (middle, inside(CGPoint(x: middle.x + 60, y: middle.y - 60)))
        case .action:
            return (middle, middle)
        }
    }

    private static func smooth(_ value: Double, from start: Double, to end: Double) -> Double {
        let x = min(max((value - start) / (end - start), 0), 1)
        return x * x * (3 - 2 * x)
    }
}
