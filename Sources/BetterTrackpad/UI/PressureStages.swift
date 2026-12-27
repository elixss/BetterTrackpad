import GestureCore
import SwiftUI

/// Druckstufen des gewählten Felds: oben was jede Stufe tut, darunter der echte Druck mit
/// einem ziehbaren Griff je Stufe.
struct PressureStages: View {
    @ObservedObject var settings: AppSettings
    var feed: TouchFeed
    var selection: UUID?
    @Binding var stage: Int
    /// Unter der gedrückten Maus, und ob sie sich schon gelöst hat.
    @State private var pressed: Int?
    @State private var isLifted = false
    @State private var start = CGPoint.zero

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let index = settings.data.grid.fields.firstIndex(where: { $0.id == selection }) {
                stages(settings.data.grid.fields[index], index)
            } else {
                Text("Click Stages").font(.headline)
                Text("Select a field to give it more actions for a harder press.")
                    .font(.callout).foregroundStyle(.subdued)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if settings.pressureMode == .grams {
                    PressureTrack(feed: feed, thresholds: [settings.data.minimumPressure])
                } else {
                    stageBar
                }
            }
        }
        .padding(16)
        // Füllt die Spalte, damit beide Spalten unten bündig abschließen.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card()
    }

    @ViewBuilder
    private func stages(_ field: GridField, _ index: Int) -> some View {
        let thresholds = settings.thresholds(of: field)
        let used = field.occupiedStages
        let isAction = field.function == .action
        // Die Auswahl der Presets öffnet sich schon beim Auflegen.
        let hasStages = !field.opensChooser
        let enabled = settings.data.enabledStages
        // Liegt nur eine Aktion da und Auflegen tut nichts, gilt sie für den ersten Klick.
        let isOnly = settings.data.startsWithClick && used == [0]
        HStack {
            Text("Click Stages").font(.headline)
            Spacer()
            if settings.pressureMode == .grams, field.minimumPressure != nil {
                Button("Use Value from Settings") { settings.data.grid.fields[index].minimumPressure = nil }
                    .cardButton()
                    .controlSize(.small)
            }
        }
        .frame(height: 20)
        // Bei der einzigen Aktion steht der erste Klick schon da, auch wenn sie unter 0 liegt.
        // Das gesperrte Auflegen kommt dann davor.
        let locksRest = hasStages && !enabled.contains(0) && (isOnly || !used.contains(0))
        let shown = !hasStages ? [0] : (0...GridField.maximumLevels).filter {
            used.contains($0) || !(isOnly && $0 == 1) && !(locksRest && $0 == 0)
        }
        let locked = shown.filter { hasStages && !used.contains($0) && !enabled.contains($0) }
        HStack(spacing: 10) {
            if locksRest { lockedTile(0) }
            ForEach(field.slots(shown)) { slot in
                let number = slot.stage
                if locked.contains(number) {
                    lockedTile(number)
                } else if hasStages, !used.contains(number) {
                    addTile(number, field, index)
                } else {
                    tile(
                        number, isAction ? field.activeActions[number].title : field.title,
                        isSelected: number == stage || used.count == 1, isOnly: isOnly, reason: reason(number, field)
                    ) {
                        if isAction {
                            MacroIcon(macro: field.activeActions[number], size: 15)
                        } else {
                            FieldIcon(field: field, size: 15)
                        }
                    }
                    .scaleEffect(isLifted && pressed == number ? 1.05 : 1)
                    .shadow(color: .black.opacity(isLifted && pressed == number ? 0.5 : 0), radius: 8)
                    .zIndex(isLifted && pressed == number ? 1 : 0)
                }
            }
        }
        // Die Plätze stehen fest, auch während die Aktionen darüber hinweggleiten.
        .background {
            HStack(spacing: 10) {
                ForEach((locksRest ? [Self.lockedRest] : []) + shown, id: \.self) { number in
                    Color.clear.stageFrame(StageKey(field: field.id, stage: number))
                }
            }
        }
        .overlayPreferenceValue(StageFrames.self) { anchors in
            if hasStages {
                GeometryReader { proxy in
                    let all = Dictionary(uniqueKeysWithValues: anchors.map { ($0.key.stage, proxy[$0.value]) })
                    // Auf gesperrte Stufen lässt sich nichts legen.
                    let frames = all.filter { $0.key != Self.lockedRest && !locked.contains($0.key) }
                    MouseCatcher(
                        onBegan: { point in
                            pressed = frames.first { $0.value.contains(point) }?.key
                            start = point
                        },
                        onMoved: { drag(to: $0, frames, field, index) },
                        onEnded: { finish(field, index) },
                        onHold: { _ in lift(field) },
                        toolTips: used.compactMap { number in
                            guard let frame = frames[number], let text = reason(number, field) else { return nil }
                            return .init(frame: frame, text: text)
                        } + all.filter { frames[$0.key] == nil }.map { .init(frame: $0.value, text: Self.lockedText) })
                }
            }
        }
        if hasStages {
            Text(isAction
                ? "Drag an action to another stage to swap them."
                : field.stage > 0
                    ? "Press this hard to start. Then you can ease off and slide; it ends when you lift."
                    : "Drag it to a click stage to start it by pressing.")
                .font(.callout).foregroundStyle(.subdued)
                .fixedSize(horizontal: false, vertical: true)
        }
        Spacer(minLength: 0)
        if settings.pressureMode == .grams {
            PressureTrack(feed: feed, thresholds: thresholds, selected: stage) { number, pressure in
                set(pressure, number, index)
            } select: {
                stage = $0
            }
        } else {
            stageBar
        }
    }

    // MARK: - Tauschen

    private func lift(_ field: GridField) {
        guard !isLifted, let pressed, field.occupiedStages.contains(pressed) else { return }
        withAnimation(.spring(duration: 0.2)) {
            isLifted = true
            stage = pressed
        }
        swapHaptic()
    }

    private func drag(to point: CGPoint, _ frames: [Int: CGRect], _ field: GridField, _ index: Int) {
        // Ein Klick darf etwas verwackeln.
        if !isLifted, hypot(point.x - start.x, point.y - start.y) > 5 { lift(field) }
        guard isLifted, let pressed, let other = frames.first(where: { $0.value.contains(point) })?.key,
              other != pressed, settings.data.grid.fields.indices.contains(index)
        else { return }
        withAnimation(.spring(duration: 0.25)) {
            guard settings.data.grid.fields[index].swapActions(
                pressed, other, grams: settings.data.minimumPressure) else { return }
            self.pressed = other
            stage = other
            swapHaptic()
        }
    }

    private func finish(_ field: GridField, _ index: Int) {
        if !isLifted, let pressed {
            if field.occupiedStages.contains(pressed) { stage = pressed } else { add(pressed, to: field, index) }
        }
        withAnimation(.spring(duration: 0.2)) { isLifted = false }
        pressed = nil
    }

    private func add(_ number: Int, to field: GridField, _ index: Int) {
        withAnimation(.spring(duration: 0.25)) {
            var changed = field
            // Regler und Timer liegen immer nur auf einer Stufe.
            guard field.function == .action else {
                changed.stage = number
                settings.data.grid.fields[index] = changed
                return stage = number
            }
            // Die einzige Aktion lag bisher auf dem ersten Klick und soll dort bleiben.
            if settings.data.startsWithClick, field.levels.isEmpty {
                changed.addLevel(MacroAction(copying: field.action), grams: settings.data.minimumPressure)
            }
            changed.setAction(MacroAction(kind: .missionControl), at: number, grams: settings.data.minimumPressure)
            settings.data.grid.fields[index] = changed
            stage = number
        }
    }

    private var stageBar: some View {
        ClickStageBar(feed: feed).frame(height: 12).padding(.bottom, 6)
    }

    static func title(_ stage: Int) -> LocalizedStringKey {
        switch stage {
        case 0: return "Rest"
        case 1: return "First Click"
        default: return "Second Click"
        }
    }

    static func unavailable(_ action: MacroAction) -> String { unavailable(action.title) }

    /// Warum die Aktion fürs Auflegen nie läuft.
    private static func unavailable(_ title: String) -> String {
        String(localized: "“\(title)” never runs because resting a finger does nothing. You can change that in Settings under Resting.")
    }

    /// Warum diese Stufe nicht gilt, oder `nil`.
    private func reason(_ number: Int, _ field: GridField) -> String? {
        let enabled = settings.data.enabledStages
        let used = field.occupiedStages
        guard !enabled.contains(number), !(used == [0] && enabled.contains(1)) else { return nil }
        let title = field.function == .action ? field.activeActions[number].title : field.title
        if used.contains(where: enabled.contains) || number != used.first {
            return number == 0
                ? Self.unavailable(title)
                : String(localized: "“\(title)” never runs because this click stage is off. You can change that in Settings under Click Stages.")
        }
        return String(localized: "This click stage is off in Settings, so “\(title)” runs at the next one that is on.")
    }

    private func tile(
        _ number: Int, _ title: String, isSelected: Bool, isOnly: Bool, reason: String?,
        @ViewBuilder icon: () -> some View
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        // Auflegen tut nichts, diese Aktion ist also nicht erreichbar.
        let isOff = reason != nil
        let color = isOff ? Color.gray : Color(nsColor: PressureMeter.colors[isOnly ? 1 : number])
        return Button { stage = number } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    if isOff {
                        Image(systemName: "nosign").font(.system(size: 10, weight: .bold)).foregroundStyle(.orange)
                    } else {
                        Circle().fill(color).frame(width: 8, height: 8)
                    }
                    Text(Self.title(isOnly ? 1 : number)).font(.caption).foregroundStyle(.subdued).lineLimit(1)
                        .contentTransition(.opacity)
                }
                HStack(spacing: 8) {
                    icon().frame(width: 22, height: 22)
                    Text(verbatim: title).font(.callout.weight(.medium)).lineLimit(1)
                }
                .opacity(isOff ? 0.45 : 1)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(color.opacity(isSelected ? 0.22 : 0.08), in: shape)
            .overlay {
                shape.strokeBorder(
                    color.opacity(isSelected ? 0.9 : isOff ? 0.6 : 0.25),
                    style: StrokeStyle(lineWidth: isSelected ? 1.5 : 1, dash: isOff ? [4, 4] : []))
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .help(reason ?? "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Steht für das gesperrte Auflegen, wenn unter 0 schon die Aktion für den ersten Klick liegt.
    private static let lockedRest = -1

    private static var lockedText: String {
        String(localized: "This click stage is off. You can turn it on in Settings under Click Stages.")
    }

    private func lockedTile(_ number: Int) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return VStack(alignment: .leading, spacing: 8) {
            Text(Self.title(number)).font(.caption)
            Label("Off in Settings", systemImage: "lock.fill").font(.callout).frame(height: 22)
        }
        .lineLimit(1)
        .foregroundStyle(.white.opacity(0.4))
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.black.opacity(0.18), in: shape)
        .overlay { shape.strokeBorder(.white.opacity(0.1), lineWidth: 1) }
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text(verbatim: Self.lockedText))
    }

    private func addTile(_ number: Int, _ field: GridField, _ index: Int) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        let isFirst = number == (0...GridField.maximumLevels).first {
            !field.occupiedStages.contains($0) && settings.data.enabledStages.contains($0)
        }
        return Button { add(number, to: field, index) } label: {
            VStack(alignment: .leading, spacing: 8) {
                Text(Self.title(number)).font(.caption).foregroundStyle(.subdued)
                Label(
                    field.function == .action ? "Add Action" : "Start Here",
                    systemImage: field.function == .action ? "plus" : "arrow.right.to.line").font(.callout).frame(height: 22)
            }
            .lineLimit(1)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
                .overlay {
                    shape.strokeBorder(.white.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .tutorialMark(isFirst ? .addStage : nil, cornerRadius: 14)
    }

    /// Lässt nach unten und oben Platz für die übrigen Stufen.
    private func set(_ pressure: Double, _ number: Int, _ index: Int) {
        guard settings.data.grid.fields.indices.contains(index) else { return }
        var field = settings.data.grid.fields[index]
        let thresholds = field.thresholds(grams: settings.data.minimumPressure)
        guard thresholds.indices.contains(number), number == 0 || field.function == .action else { return }
        let step = (pressure / 5).rounded() * 5
        if number == 0 {
            field.minimumPressure = min(max(step, 0), AppSettings.pressures.upperBound)
        } else {
            let above = Double(thresholds.count - 1 - number) * GridField.levelGap
            let highest = GridField.maximumLevelPressure - above
            field.levels[number - 1].pressure = min(max(step, thresholds[number - 1] + GridField.levelGap), highest)
        }
        settings.data.grid.fields[index] = field
    }
}

/// Der echte Druck als breiter Balken. Mit `change` sitzt auf jeder Schwelle ein Griff.
private struct PressureTrack: View {
    var feed: TouchFeed
    var thresholds: [Double]
    var selected = 0
    var change: ((Int, Double) -> Void)?
    var select: (Int) -> Void = { _ in }
    @State private var dragged: Int?

    private static let inset: CGFloat = 14
    private static let maximum = GridField.maximumLevelPressure

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width - 2 * Self.inset
            PressureMeter(
                feed: feed, thresholds: thresholds, maximum: Self.maximum, showsMarks: change == nil)
                .frame(width: width, height: 12)
                .offset(x: Self.inset, y: 6)
            if let change {
                ForEach(Array(thresholds.enumerated()), id: \.offset) { number, pressure in
                    handle(number, pressure)
                        .position(x: Self.inset + pressure / Self.maximum * width, y: 22)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(PressureStages.title(number)))
                        .accessibilityValue(Text(verbatim: PressureSlider.text(pressure)))
                        .accessibilityAdjustableAction { direction in
                            change(number, pressure + (direction == .increment ? 5 : -5))
                        }
                }
                MouseCatcher(
                    onBegan: { point in
                        let pressure = (point.x - Self.inset) / width * Self.maximum
                        dragged = thresholds.indices.min {
                            abs(thresholds[$0] - pressure) < abs(thresholds[$1] - pressure)
                        }
                        if let dragged { select(dragged) }
                    },
                    onMoved: { point in
                        if let dragged { change(dragged, (point.x - Self.inset) / width * Self.maximum) }
                    },
                    onEnded: { dragged = nil })
                    .accessibilityHidden(true)
            }
        }
        .frame(height: change == nil ? 24 : 44)
    }

    private func handle(_ number: Int, _ pressure: Double) -> some View {
        VStack(spacing: 3) {
            Circle()
                .fill(Color(nsColor: PressureMeter.colors[number]))
                .strokeBorder(.white, lineWidth: number == selected ? 3 : 2)
                .frame(width: 22, height: 22)
                .shadow(color: .black.opacity(0.4), radius: 3, y: 1)
            Text(verbatim: PressureSlider.text(pressure))
                .font(.system(size: 11, weight: .medium)).monospacedDigit().fixedSize()
        }
    }
}
