import SwiftUI

/// Was das Hauptfenster gerade zeigt: die echten Presets oder das Tutorial.
@MainActor
final class EditorState: ObservableObject {
    private static let seenKey = "editorTutorialSeen"

    @Published private(set) var tutorial: EditorTutorial?
    /// Beim ersten Öffnen lädt eine Karte dazu ein.
    @Published private(set) var offersTutorial = !UserDefaults.standard.bool(forKey: seenKey)

    /// Die Erklärung, wofür das Recht gebraucht wird.
    @Published var showsAccessInfo = false
    @Published private(set) var offersAccess = !UserDefaults.standard.bool(forKey: accessKey)
    private static let accessKey = "accessCardDismissed"

    func dismissAccess() {
        UserDefaults.standard.set(true, forKey: Self.accessKey)
        withAnimation(.spring(duration: 0.3)) { offersAccess = false }
    }

    func startTutorial(_ data: SettingsData) {
        showsAccessInfo = false
        dismissOffer()
        withAnimation(.spring(duration: 0.35)) { tutorial = EditorTutorial(data) }
        // Wer hier mit der Maus drückt und hält, soll keine Geste auslösen.
        MultitouchMonitor.shared.setSuspendsGestures(true, for: .tutorial)
    }

    func endTutorial() {
        withAnimation(.spring(duration: 0.35)) { tutorial = nil }
        MultitouchMonitor.shared.setSuspendsGestures(false, for: .tutorial)
    }

    func dismissOffer() {
        UserDefaults.standard.set(true, forKey: Self.seenKey)
        withAnimation(.spring(duration: 0.3)) { offersTutorial = false }
    }
}

/// Führt durch das Bauen eines Presets. Jeder Schritt gilt, sobald man ihn wirklich gemacht
/// hat. Das Übungs-Preset liegt nur im Speicher.
@MainActor
final class EditorTutorial: ObservableObject {
    enum Step: CaseIterable {
        case intro, create, action, move, resize, addStage, save, finished

        var part: Part? {
            switch self {
            case .intro, .create, .move, .resize: return .grid
            case .addStage: return .stages
            case .action, .save: return .inspector
            case .finished: return nil
            }
        }
    }

    /// Der Teil des Fensters, um den es geht. Der Rest tritt zurück.
    enum Part { case grid, stages, inspector }

    let settings: AppSettings
    let steps: [Step]
    @Published private(set) var step = Step.intro
    @Published private(set) var isDone = false
    /// Das Feld, um das es geht. Es entsteht im ersten Schritt.
    @Published private(set) var fieldID: UUID?
    /// Der Stand zu Beginn des Schritts.
    private var start: GridLayout

    init(_ data: SettingsData) {
        let layout = GridLayout(columns: 5, rows: 4, fields: [
            GridField(area: GridArea(column: 0, row: 0, rows: 4), function: .volume),
            GridField(area: GridArea(column: 4, row: 0), action: MacroAction(kind: .playPause)),
        ])
        let preset = GridPreset(name: String(localized: "Practice"), layout: layout)
        var data = data
        data.presets = [preset]
        data.presetID = preset.id
        data.drafts = [:]
        data.presetShortcuts = [:]
        data.pressureMode = .clicks
        data.restMode = .starts
        data.disabledClicks = []
        data.fieldDefaults = FieldDefaults(stage: 0)
        settings = AppSettings(practice: data)
        // Ohne Force Touch gibt es keine Klickstufen.
        let hasStages = settings.pressureMode != .off
        steps = Step.allCases.filter { hasStages || $0 != .addStage }
        start = layout
        settings.onChange = { [weak self] in self?.check() }
    }

    private var field: GridField? { settings.data.grid.fields.first { $0.id == fieldID } }
    private var oldField: GridField? { start.fields.first { $0.id == fieldID } }

    // MARK: - Prüfen

    private func check() {
        guard step != .intro, step != .finished else { return }
        // Gelöscht oder verworfen: Ohne Feld geht es nicht weiter, also noch einmal von vorn.
        if step != .create, field == nil { return begin(.create) }
        guard !isDone, isFulfilled else { return }
        complete()
    }

    private var isFulfilled: Bool {
        guard step != .create else {
            // Jede Größe zählt, auch ein einzelner Klick.
            guard let new = settings.data.grid.fields.first(where: { field in
                !start.fields.contains { $0.id == field.id }
            }) else { return false }
            fieldID = new.id
            return true
        }
        guard let field, let oldField else { return false }
        switch step {
        case .intro, .create, .finished: return false
        case .action:
            return field.function == .action && !field.opensChooser && !field.action.matches(oldField.action)
        case .move:
            return (field.area.column, field.area.row) != (oldField.area.column, oldField.area.row)
        case .resize:
            return (field.area.columns, field.area.rows) != (oldField.area.columns, oldField.area.rows)
        case .addStage: return field.usedStages.count > 1
        case .save: return !settings.data.isEdited
        }
    }

    private func complete() {
        withAnimation(.spring(duration: 0.25)) { isDone = true }
        let current = step
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { [weak self] in
            guard let self, step == current, isDone, let index = steps.firstIndex(of: current) else { return }
            begin(steps[index + 1])
        }
    }

    private func begin(_ next: Step) {
        start = settings.data.grid
        withAnimation(.spring(duration: 0.35)) {
            isDone = false
            step = next
            if next == .create { fieldID = nil }
        }
    }

    /// Die Einführung ist gelesen.
    func startBuilding() {
        if step == .intro { begin(.create) }
    }

    // MARK: - Zeigen

    /// Was im Raster zu tun ist: das Ziel und der Weg der Maus dorthin.
    struct Guide: Equatable {
        enum Path { case across, middle, corner }

        var target: GridArea
        /// Wo das Feld gerade liegt. Beim Anlegen gibt es noch keins.
        var origin: GridArea
        var path: Path
    }

    var guide: Guide? {
        guard !isDone else { return nil }
        if step == .create { return newArea.map { Guide(target: $0, origin: $0, path: .across) } }
        guard let area = field?.area else { return nil }
        switch step {
        case .move: return freeArea(for: area).map { Guide(target: $0, origin: area, path: .middle) }
        case .resize: return otherSize(of: area).map { Guide(target: $0, origin: area, path: .corner) }
        default: return nil
        }
    }

    private var newArea: GridArea? {
        settings.data.grid.areaForCopy(of: GridArea(column: 1, row: 1, columns: 2))
    }

    private func freeArea(for area: GridArea) -> GridArea? {
        let grid = settings.data.grid
        return (0..<grid.rows).flatMap { row in
            (0..<grid.columns).map {
                GridArea(column: $0, row: row, columns: area.columns, rows: area.rows)
            }
        }.first { $0 != area && grid.isFree($0, except: fieldID) }
    }

    private func otherSize(of area: GridArea) -> GridArea? {
        [(1, 0), (0, 1), (-1, 0), (0, -1)].map { columns, rows in
            GridArea(
                column: area.column, row: area.row,
                columns: area.columns + columns, rows: area.rows + rows)
        }.first { $0.columns > 0 && $0.rows > 0 && settings.data.grid.isFree($0, except: fieldID) }
    }

    /// Erledigt den Schritt selbst. Klappt das nicht, geht es trotzdem weiter.
    func showStep() {
        guard !isDone, step != .intro, step != .finished else { return }
        withAnimation(.spring(duration: 0.5)) { perform() }
        if !isDone, step != .create { complete() }
    }

    private func perform() {
        if step == .create {
            if let newArea { _ = settings.addField(newArea) }
            return
        }
        if step == .save { return settings.data.savePreset() }
        var grid = settings.data.grid
        guard let index = grid.fields.firstIndex(where: { $0.id == fieldID }) else { return }
        let area = grid.fields[index].area
        switch step {
        case .action:
            grid.fields[index].function = .action
            grid.fields[index].action = MacroAction(kind: grid.fields[index].action.kind == .copy ? .paste : .copy)
        case .move:
            // Ist das Feld dafür zu groß, wird es kleiner.
            grid.fields[index].area = freeArea(for: area)
                ?? GridArea(column: area.endColumn - 1, row: area.endRow - 1)
        case .resize:
            guard let size = otherSize(of: area) else { return }
            grid.fields[index].area = size
        case .addStage:
            guard let stage = (0...GridField.maximumLevels).first(where: {
                !grid.fields[index].usedStages.contains($0)
            }) else { return }
            grid.fields[index].setAction(MacroAction(kind: .paste), at: stage, grams: 0)
        case .intro, .create, .save, .finished: return
        }
        settings.data.grid = grid
    }
}

/// Zeigt während des Tutorials statt der Kopfzeile, was zu tun ist.
struct EditorTutorialBar: View {
    @ObservedObject var tutorial: EditorTutorial
    var end: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            GlassBadge(symbol: symbol, tint: tutorial.isDone || isFinished ? .green : .accentColor, size: 48)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(tutorial.isDone ? "Well done!" : title).font(.title2.bold())
                    if !isFinished {
                        Text("Step \(number) of \(tutorial.steps.count - 2)")
                            .font(.callout).foregroundStyle(.subdued)
                    }
                }
                Text(hint).font(.system(size: 14)).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            if isFinished {
                Button("Done", action: end).glassButton(prominent: true).keyboardShortcut(.defaultAction)
            } else {
                Button("End Tutorial", action: end).glassButton()
                Button("Do It for Me") { tutorial.showStep() }.glassButton().disabled(tutorial.isDone)
            }
        }
        .controlSize(.large)
        // Drei Zeilen Platz, damit das Raster zwischen den Schritten nicht springt.
        .frame(height: 82)
        // Die Einführung liegt über dem ganzen Fenster.
        .opacity(tutorial.step == .intro ? 0 : 1)
    }

    private var isFinished: Bool { tutorial.step == .finished }
    /// Die Einführung zählt nicht mit.
    private var number: Int { tutorial.steps.firstIndex(of: tutorial.step) ?? 0 }

    private var symbol: String {
        if tutorial.isDone { return "checkmark" }
        switch tutorial.step {
        case .intro, .create: return "plus.square.dashed"
        case .action: return "bolt.fill"
        case .move: return "arrow.up.and.down.and.arrow.left.and.right"
        case .resize: return "arrow.up.left.and.arrow.down.right"
        case .addStage: return "square.stack.3d.up.fill"
        case .save: return "square.and.arrow.down.fill"
        case .finished: return "checkmark"
        }
    }

    private var title: LocalizedStringKey {
        switch tutorial.step {
        case .intro, .create: return "Create a Field"
        case .action: return "Choose What It Does"
        case .move: return "Move the Field"
        case .resize: return "Change Its Size"
        case .addStage: return "Add a Second Action"
        case .save: return "Save the Preset"
        case .finished: return "You Can Build Your Own Presets Now"
        }
    }

    private var hint: LocalizedStringKey {
        switch tutorial.step {
        case .intro, .create:
            return "Move the pointer to the marked spot. Press and hold, drag to the right, then let go."
        case .action:
            return "On the right, click “\(MacroKind.missionControl.title)” and choose “\(MacroKind.Category.editing.title)”, then “\(MacroKind.copy.title)”. Any other action works, too."
        case .move:
            return "Press and hold in the middle of the field, then drag it to the marked spot."
        case .resize:
            return "Drag the white dot in the lower-right corner of the field."
        case .addStage:
            return "A field can do something else when you press harder. Below the grid, click the marked “Add Action”."
        case .save:
            return "Click “Save” at the lower right. Until then, “Revert” takes back your changes."
        case .finished:
            return "This was only practice, your own presets haven't changed. Tip: To swap two fields, drag one onto the other and hold."
        }
    }
}

/// Erklärt vor dem ersten Schritt, worum es geht, und nimmt dafür das ganze Fenster ein.
struct EditorTutorialIntro: View {
    /// Wer das Trackpad berührt, sieht hier gleich den eigenen Finger.
    var feed: TouchFeed
    var tutorial: EditorTutorial
    var end: () -> Void

    var body: some View {
        VStack(spacing: 28) {
            VStack(spacing: 10) {
                Text("This Is Your Trackpad").font(.system(size: 34, weight: .bold))
                Text("The grid shows it from above. Each colored field does something when you use that spot with a finger. The one on the left changes the volume, for example. Now build your own field, using the mouse pointer.")
                    .font(.title3)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 600)
            }
            GridBoard(
                layout: tutorial.settings.data.grid, size: MultitouchMonitor.shared.trackpadSize,
                feed: feed)
                .frame(width: 440)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            VStack(spacing: 12) {
                Button { tutorial.startBuilding() } label: {
                    Text("Get Started").font(.title3.bold()).frame(width: 220, height: 30)
                }
                .glassButton(prominent: true)
                .keyboardShortcut(.defaultAction)
                Button("Not Now", action: end).glassButton().keyboardShortcut(.cancelAction)
            }
            .controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.6).ignoresSafeArea())
    }
}

/// Zeigt im Raster, wohin es geht, und macht die Mausbewegung in Schleife vor.
struct EditorTutorialGuide: View {
    var guide: EditorTutorial.Guide
    var layout: GridLayout
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var activeState

    private static let duration = 2.8

    var body: some View {
        GeometryReader { proxy in
            let metrics = GridMetrics(layout: layout, size: proxy.size)
            let target = metrics.frame(of: guide.target)
            let (start, end) = path(metrics)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.accentColor.opacity(0.18))
                    .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2.5, dash: [7, 5]))
                    .frame(width: target.width, height: target.height)
                    .offset(x: target.minX, y: target.minY)
                TimelineView(.animation(paused: reduceMotion || activeState == .inactive)) { context in
                    let time = reduceMotion ? 0.2 : context.date.timeIntervalSinceReferenceDate
                        .truncatingRemainder(dividingBy: Self.duration) / Self.duration
                    let way = Self.smooth(time, from: 0.3, to: 0.72)
                    let isPressed = time > 0.2 && time < 0.8
                    ZStack(alignment: .topLeading) {
                        Path { path in
                            path.move(to: start)
                            path.addLine(to: end)
                        }
                        .stroke(.white.opacity(0.45), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [1, 8]))
                        ZStack {
                            Circle().fill(.white.opacity(isPressed ? 0.35 : 0))
                                .strokeBorder(.white.opacity(isPressed ? 0.9 : 0), lineWidth: 2)
                                .frame(width: 34, height: 34)
                            // Die Spitze des Zeigers liegt auf dem Punkt, nicht seine Mitte.
                            Image(systemName: "cursorarrow")
                                .font(.system(size: 26, weight: .semibold))
                                .shadow(color: .black.opacity(0.7), radius: 3, y: 1)
                                .offset(x: 6, y: 10)
                        }
                        .position(x: start.x + (end.x - start.x) * way, y: start.y + (end.y - start.y) * way)
                        .opacity(reduceMotion ? 1 : Self.smooth(time, from: 0, to: 0.1)
                            * (1 - Self.smooth(time, from: 0.88, to: 0.98)))
                    }
                    // Wer selbst zieht, braucht keinen zweiten Zeiger.
                    .opacity(NSEvent.pressedMouseButtons == 0 ? 1 : 0)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func path(_ metrics: GridMetrics) -> (CGPoint, CGPoint) {
        let (origin, target) = (metrics.frame(of: guide.origin), metrics.frame(of: guide.target))
        switch guide.path {
        case .across:
            let inset = metrics.frame(of: GridArea(column: guide.target.column, row: guide.target.row)).width / 2
            return (CGPoint(x: target.minX + inset, y: target.midY), CGPoint(x: target.maxX - inset, y: target.midY))
        case .middle:
            return (CGPoint(x: origin.midX, y: origin.midY), CGPoint(x: target.midX, y: target.midY))
        case .corner:
            return (CGPoint(x: origin.maxX - 9, y: origin.maxY - 9), CGPoint(x: target.maxX - 9, y: target.maxY - 9))
        }
    }

    private static func smooth(_ value: Double, from start: Double, to end: Double) -> Double {
        let x = min(max((value - start) / (end - start), 0), 1)
        return x * x * (3 - 2 * x)
    }
}

private struct TutorialTargetKey: EnvironmentKey {
    static let defaultValue: EditorTutorial.Step? = nil
}

extension EnvironmentValues {
    /// Der Schritt, dessen Bedienelement gerade markiert ist.
    var tutorialTarget: EditorTutorial.Step? {
        get { self[TutorialTargetKey.self] }
        set { self[TutorialTargetKey.self] = newValue }
    }
}

/// Rahmt ein Bedienelement pulsierend ein, solange sein Schritt dran ist.
private struct TutorialMark: ViewModifier {
    var step: EditorTutorial.Step?
    var cornerRadius: CGFloat
    var outset: CGFloat
    @Environment(\.tutorialTarget) private var target
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.overlay {
            if let step, target == step {
                let shape = RoundedRectangle(cornerRadius: cornerRadius + outset, style: .continuous)
                if reduceMotion {
                    shape.strokeBorder(.white, lineWidth: 3).padding(-outset).allowsHitTesting(false)
                } else {
                    shape.strokeBorder(.white, lineWidth: 3).padding(-outset)
                        .phaseAnimator([1, 0.3]) { ring, opacity in
                            ring.opacity(opacity)
                        } animation: { _ in .easeInOut(duration: 0.7) }
                        .allowsHitTesting(false)
                }
            }
        }
    }
}

extension View {
    /// `outset` ist der Abstand nach außen, 0 dort, wo der Rahmen sonst abgeschnitten wäre.
    func tutorialMark(
        _ step: EditorTutorial.Step?, cornerRadius: CGFloat, outset: CGFloat = 4
    ) -> some View {
        modifier(TutorialMark(step: step, cornerRadius: cornerRadius, outset: outset))
    }
}

/// Lädt beim ersten Öffnen zum Tutorial ein.
struct EditorTutorialOffer: View {
    var start: () -> Void
    var dismiss: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "graduationcap.fill").font(.title2).foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text("New Here?").font(.headline)
                Text("Build your first preset step by step. Recommended, takes about two minutes.")
                    .font(.callout).foregroundStyle(.subdued)
            }
            Spacer()
            Button("Not Now", action: dismiss).cardButton()
            Button("Start Tutorial", action: start).cardButton(prominent: true)
        }
        .padding(14)
        .card(cornerRadius: 20)
    }
}
