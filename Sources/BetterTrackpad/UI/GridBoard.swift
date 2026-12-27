import AppKit
import GestureCore
import SwiftUI

/// Rechnet zwischen Zellen und Punkten um.
struct GridMetrics {
    var layout: GridLayout
    var size: CGSize
    var padding: CGFloat = 6
    var gap: CGFloat = 6

    private var cell: CGSize {
        CGSize(
            width: (size.width - 2 * padding + gap) / CGFloat(layout.columns),
            height: (size.height - 2 * padding + gap) / CGFloat(layout.rows))
    }

    func frame(of area: GridArea) -> CGRect {
        CGRect(
            x: padding + CGFloat(area.column) * cell.width,
            y: padding + CGFloat(area.row) * cell.height,
            width: CGFloat(area.columns) * cell.width - gap,
            height: CGFloat(area.rows) * cell.height - gap)
    }

    /// Punkte außerhalb zählen zur nächsten Zelle, damit Ziehen über den Rand funktioniert.
    func cell(at point: CGPoint) -> GridCell {
        func index(_ value: CGFloat, _ length: CGFloat, _ count: Int) -> Int {
            min(max(Int(((value - padding + gap / 2) / length).rounded(.down)), 0), count - 1)
        }
        return GridCell(
            column: index(point.x, cell.width, layout.columns),
            row: index(point.y, cell.height, layout.rows))
    }
}

/// Das Trackpad mit Raster und Feldern.
struct GridBoard: View {
    var layout: GridLayout
    var size: TrackpadSize
    var feed: TouchFeed
    var selection: UUID?
    /// Entsteht gerade durch Ziehen.
    var draft: GridArea?
    /// Alle Aktionen eines Felds zeigen, sofern die weiteren gerade gelten.
    var showsLevels = true
    /// Bloßes Auflegen tut nichts.
    var startsWithClick = false
    /// Welche Aktion des ausgewählten Felds gerade bearbeitet wird.
    var stage = 0
    /// Wird gerade auf eine andere Stufe gezogen.
    var lifted: StageKey?
    /// Mit diesem Feld tauscht das gezogene gleich den Platz.
    var target: UUID?
    /// Für VoiceOver; mit der Maus wählt `GridEditor` aus.
    var select: ((UUID) -> Void)?

    var body: some View {
        GeometryReader { proxy in
            let metrics = GridMetrics(layout: layout, size: proxy.size)
            ZStack(alignment: .topLeading) {
                TrackpadWell()
                Canvas { context, _ in
                    let style = StrokeStyle(lineWidth: 1, dash: [4, 4])
                    for row in 0..<layout.rows {
                        for column in 0..<layout.columns
                        where layout.field(at: GridCell(column: column, row: row)) == nil {
                            let frame = metrics.frame(of: GridArea(column: column, row: row))
                            context.stroke(
                                Path(roundedRect: frame.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 14),
                                with: .color(.white.opacity(0.16)), style: style)
                        }
                    }
                }
                GlassGroup(spacing: 4) {
                    ZStack(alignment: .topLeading) {
                        ForEach(layout.fields) { field in
                            let frame = metrics.frame(of: field.area)
                            FieldTile(
                                field: field, isSelected: field.id == selection, showsLevels: showsLevels,
                                startsWithClick: startsWithClick, stage: field.id == selection ? stage : nil,
                                lifted: lifted?.field == field.id ? lifted?.stage : nil)
                                .frame(width: frame.width, height: frame.height)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(field.accessibilityTitle)
                                .accessibilityAddTraits(field.id == selection ? [.isButton, .isSelected] : .isButton)
                                .accessibilityAction { select?(field.id) }
                                .offset(x: frame.minX, y: frame.minY)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                // Über dem Glas, darunter wäre der Rahmen nicht zu sehen.
                if let field = layout.fields.first(where: { $0.id == target }) {
                    let frame = metrics.frame(of: field.area)
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(.white.opacity(0.15))
                        .strokeBorder(.white, style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                        .frame(width: frame.width, height: frame.height)
                        .offset(x: frame.minX, y: frame.minY)
                }
                if let draft {
                    let frame = metrics.frame(of: draft)
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.accentColor.opacity(0.35))
                        .strokeBorder(Color.accentColor, lineWidth: 2)
                        .frame(width: frame.width, height: frame.height)
                        .offset(x: frame.minX, y: frame.minY)
                }
                TouchDots(feed: feed)
            }
        }
        .aspectRatio(size.width / size.height, contentMode: .fit)
    }
}

private struct FieldTile: View {
    var field: GridField
    var isSelected: Bool
    var showsLevels: Bool
    var startsWithClick: Bool
    /// `nil`, wenn das Feld nicht ausgewählt ist.
    var stage: Int?
    /// Diese Stufe wird gerade gezogen. Dann zeigen sich auch die leeren.
    var lifted: Int?

    private var hasLevels: Bool { lifted != nil || showsLevels && !field.activeLevels.isEmpty }
    /// Die Aktion, deren Name im Feld steht.
    private var current: Int {
        guard hasLevels else { return 0 }
        let used = field.usedStages
        if let stage, used.contains(stage) { return stage }
        return used.first { $0 > 0 || !startsWithClick } ?? 0
    }

    var body: some View {
        // In sehr flachen Feldern bleibt nur das Symbol.
        ViewThatFits(in: .vertical) {
            VStack(spacing: 2) {
                if hasLevels { stages } else { icon.frame(height: 22) }
                if field.function.slider != nil {
                    Image(systemName: field.isHorizontal ? "arrow.left.and.right" : "arrow.up.and.down")
                        .font(.system(size: 10, weight: .bold)).opacity(0.6)
                }
                if showsLevels, field.function != .action, field.stage > 0 {
                    // Die Farbe der Stufe, auf der er beginnt, wie bei den Aktionen.
                    Capsule().fill(Color(nsColor: PressureMeter.colors[field.stage])).frame(width: 17, height: 2.5)
                }
                if field.function.slider != nil {
                    EmptyView()
                } else {
                    Text(hasLevels ? field.activeActions[current].title : field.title)
                        .font(.system(size: 10, weight: .medium))
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            if hasLevels { stages } else { icon }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 3)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(.white)
        .glassControl(
            RoundedRectangle(cornerRadius: 16, style: .continuous),
            tint: field.function.tint, isSelected: isSelected)
    }

    private var icon: some View { FieldIcon(field: field, size: 17) }

    /// Alle Aktionen nebeneinander, in schmalen Feldern kleiner oder untereinander.
    private var stages: some View {
        ViewThatFits {
            row(HStackLayout(spacing: 4), CGSize(width: 34, height: 30), icon: 14)
            row(HStackLayout(spacing: 3), CGSize(width: 25, height: 26), icon: 11)
            row(VStackLayout(spacing: 3), CGSize(width: 30, height: 26), icon: 12)
            row(HStackLayout(spacing: 1), CGSize(width: 12.5, height: 20), icon: 7.5)
        }
    }

    private var shownStages: [Int] { lifted == nil ? field.usedStages : Array(0...GridField.maximumLevels) }

    private func row(_ layout: some Layout, _ size: CGSize, icon: CGFloat) -> some View {
        layout { chips(size, icon: icon) }
            // Die Plätze stehen fest, auch während die Aktionen darüber hinweggleiten.
            .background {
                layout {
                    ForEach(shownStages, id: \.self) { index in
                        Color.clear.frame(width: size.width, height: size.height)
                            .stageFrame(StageKey(field: field.id, stage: index))
                    }
                }
            }
    }

    /// Der Strich hat die Farbe der Stufe, wie in `PressureStages`.
    private func chips(_ size: CGSize, icon: CGFloat) -> some View {
        ForEach(field.slots(shownStages)) { slot in
            let index = slot.stage
            let action = field.usedStages.contains(index) ? field.activeActions[index] : nil
            VStack(spacing: 2) {
                let isOff = startsWithClick && index == 0
                Group {
                    if let action { MacroIcon(macro: action, size: icon) } else { Color.clear }
                }
                .frame(maxHeight: .infinity)
                .opacity(isOff ? 0.35 : 1)
                Capsule()
                    .fill(isOff ? .white.opacity(0.35) : Color(nsColor: PressureMeter.colors[index]))
                    .frame(width: size.width * 0.5, height: 2.5)
            }
            .padding(.vertical, 3)
            .frame(width: size.width, height: size.height)
            .background {
                let shape = RoundedRectangle(cornerRadius: size.width * 0.24, style: .continuous)
                // Auflegen tut nichts, diese Aktion ist also nicht erreichbar.
                if startsWithClick && index == 0 || action == nil {
                    shape.strokeBorder(.white.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                } else {
                    shape.fill(.black.opacity(index == current ? 0.45 : 0.18))
                }
            }
            .overlay {
                if index == lifted {
                    RoundedRectangle(cornerRadius: size.width * 0.24, style: .continuous)
                        .strokeBorder(.white, lineWidth: 1.5)
                }
            }
            .scaleEffect(index == lifted ? 1.15 : 1)
            .zIndex(index == lifted ? 1 : 0)
        }
    }
}

struct FieldIcon: View {
    var field: GridField
    var size: CGFloat

    var body: some View {
        if field.function == .action {
            MacroIcon(macro: field.mainAction, size: size)
        } else {
            Image(systemName: field.function.symbol).font(.system(size: size, weight: .semibold))
        }
    }
}

/// Raster zum Bearbeiten: Ziehen über freie Zellen legt ein Feld an, Ziehen am Feld
/// verschiebt es, Ziehen an seiner rechten unteren Ecke ändert die Größe. Wer dabei auf einem
/// anderen Feld hält, tauscht die beiden. Hält man eine Aktion im Feld, lässt sie sich auf eine
/// andere Klickstufe ziehen.
struct GridEditor: View {
    @ObservedObject var settings: AppSettings
    var size: TrackpadSize
    var feed: TouchFeed
    @Binding var selection: UUID?
    @Binding var stage: Int
    @State private var draft: GridArea?
    @State private var drag: Drag?
    @State private var target: UUID?

    private enum Drag {
        case create(GridCell)
        case move(UUID, from: GridArea, grabbed: GridCell)
        case resize(UUID, GridArea)
        case stage(StageKey, from: CGPoint)
    }

    private var lifted: StageKey? {
        if case .stage(let key, _)? = drag { return key }
        return nil
    }

    private static let handle: CGFloat = 26

    var body: some View {
        let layout = settings.data.grid
        GridBoard(layout: layout, size: size, feed: feed, selection: selection, draft: draft,
            showsLevels: settings.pressureMode != .off, startsWithClick: settings.data.startsWithClick, stage: stage,
            lifted: lifted, target: target,
            select: { selection = $0 })
            .overlayPreferenceValue(StageFrames.self) { anchors in
                GeometryReader { proxy in
                    let frames = anchors.mapValues { proxy[$0] }
                    let metrics = GridMetrics(layout: layout, size: proxy.size)
                    if let field = layout.fields.first(where: { $0.id == selection }) {
                        let frame = metrics.frame(of: field.area)
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.black.opacity(0.75))
                            .frame(width: 18, height: 18)
                            .background(.white, in: Circle())
                            .position(x: frame.maxX - 9, y: frame.maxY - 9)
                    }
                    MouseCatcher(
                        onBegan: { begin($0, metrics, frames) }, onMoved: { move($0, metrics, frames) },
                        onEnded: end, onDelete: deleteSelected,
                        onDuplicate: duplicateSelected, onHold: { hold($0, metrics, frames) }, toolTips: toolTips(metrics))
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text("Grid"))
    }

    private func toolTips(_ metrics: GridMetrics) -> [MouseCatcher.ToolTip] {
        guard settings.pressureMode != .off, settings.data.startsWithClick else { return [] }
        return metrics.layout.fields.filter { !$0.activeLevels.isEmpty && $0.action.kind != .nothing }.map {
            MouseCatcher.ToolTip(frame: metrics.frame(of: $0.area), text: PressureStages.unavailable($0.action))
        }
    }

    private func stage(at point: CGPoint, of field: UUID, _ frames: [StageKey: CGRect]) -> Int? {
        frames.first { $0.key.field == field && $0.value.contains(point) }?.key.stage
    }

    /// Löst eine Aktion heraus oder tauscht zwei Felder.
    private func hold(_ point: CGPoint, _ metrics: GridMetrics, _ frames: [StageKey: CGRect]) {
        guard case .move(let id, let from, let grabbed)? = drag else { return }
        let cell = metrics.cell(at: point)
        if let other = settings.data.grid.field(at: cell), other.id != id {
            withAnimation(.spring(duration: 0.25)) {
                settings.data.grid.swapAreas(id, other.id)
                target = nil
            }
            drag = .move(id, from: other.area, grabbed: cell)
            swapHaptic()
        } else if cell == grabbed, settings.data.grid.fields.contains(where: { $0.id == id && $0.area == from }),
                  let stage = stage(at: point, of: id, frames) {
            withAnimation(.spring(duration: 0.25)) {
                self.stage = stage
                drag = .stage(StageKey(field: id, stage: stage), from: point)
            }
            swapHaptic()
        }
    }

    private func swapStage(_ key: StageKey, with other: Int, at point: CGPoint) {
        guard let index = settings.data.grid.fields.firstIndex(where: { $0.id == key.field }) else { return }
        withAnimation(.spring(duration: 0.25)) {
            guard settings.data.grid.fields[index].swapActions(
                key.stage, other, grams: settings.data.minimumPressure) else { return }
            stage = other
            drag = .stage(StageKey(field: key.field, stage: other), from: point)
            swapHaptic()
        }
    }

    private func begin(_ point: CGPoint, _ metrics: GridMetrics, _ frames: [StageKey: CGRect]) {
        let cell = metrics.cell(at: point)
        let layout = settings.data.grid
        if let field = layout.fields.first(where: { $0.id == selection }) {
            let frame = metrics.frame(of: field.area)
            if abs(point.x - frame.maxX) < Self.handle, abs(point.y - frame.maxY) < Self.handle,
               frame.insetBy(dx: -8, dy: -8).contains(point) {
                drag = .resize(field.id, field.area)
                return
            }
        }
        if let field = layout.field(at: cell) {
            let isSame = selection == field.id
            selection = field.id
            drag = .move(field.id, from: field.area, grabbed: cell)
            // Im ausgewählten Feld wählt ein Klick die Aktion.
            if isSame, let stage = stage(at: point, of: field.id, frames) { self.stage = stage }
        } else {
            selection = nil
            drag = .create(cell)
            draft = GridArea(column: cell.column, row: cell.row)
        }
    }

    private func move(_ point: CGPoint, _ metrics: GridMetrics, _ frames: [StageKey: CGRect]) {
        let cell = metrics.cell(at: point)
        let layout = settings.data.grid
        switch drag {
        case .create(let start)?:
            let area = GridArea.spanning(start, cell)
            // Über belegte Felder hinweg bleibt der letzte freie Bereich stehen.
            if layout.isFree(area) { draft = area }
        case .move(let id, let from, let grabbed)?:
            var area = from
            area.column = min(max(from.column + cell.column - grabbed.column, 0), layout.columns - from.columns)
            area.row = min(max(from.row + cell.row - grabbed.row, 0), layout.rows - from.rows)
            place(id, area)
            let over = settings.data.grid.field(at: cell)?.id
            let next = over == id ? nil : over
            if target != next { target = next }
        case .stage(let key, let from)?:
            // Beim Herauslösen rücken die Stufen zusammen, das allein ist noch kein Ziehen.
            guard hypot(point.x - from.x, point.y - from.y) > 6,
                  let other = stage(at: point, of: key.field, frames), other != key.stage
            else { return }
            swapStage(key, with: other, at: point)
        case .resize(let id, let from)?:
            let corner = GridCell(column: max(cell.column, from.column), row: max(cell.row, from.row))
            place(id, .spanning(GridCell(column: from.column, row: from.row), corner))
        case nil:
            break
        }
    }

    private func place(_ id: UUID, _ area: GridArea) {
        guard let index = settings.data.grid.fields.firstIndex(where: { $0.id == id }),
              settings.data.grid.fields[index].area != area,
              settings.data.grid.isFree(area, except: id)
        else { return }
        withAnimation(.spring(duration: 0.2)) { settings.data.grid.fields[index].area = area }
    }

    private func end() {
        if case .create? = drag, let draft { selection = settings.addField(draft) }
        draft = nil
        target = nil
        withAnimation(.spring(duration: 0.25)) { drag = nil }
    }

    private func duplicateSelected() {
        guard let selection else { return }
        withAnimation(.spring(duration: 0.25)) {
            self.selection = settings.duplicateField(selection) ?? selection
        }
    }

    private func deleteSelected() {
        guard let selection else { return }
        settings.removeField(selection)
        self.selection = nil
    }
}
