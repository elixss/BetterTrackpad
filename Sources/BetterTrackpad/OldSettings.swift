import Foundation

/// Bis Version 1.1.1 gab es statt Presets vier Ränder und die Mitte, danach kurz auch ein
/// einzelnes Raster. Hier wird beides zu Presets, damit niemand seine Belegung verliert.
struct OldSettings: Decodable {
    private enum Edge: String, Decodable { case top, left, right, bottom }
    private enum Function: String, Decodable { case volume, brightness, media, macros, off }
    private enum Center: String, Decodable { case timer, action, off }

    private var functions: [Edge: Function]?
    /// Bis 1.1.1 teilten sich alle Ränder eine Liste.
    private var macros: [MacroAction]?
    private var edgeMacros: [Edge: [MacroAction]]?
    private var center: Center?
    private var centerAction: MacroAction?
    private var layout: String?
    private var grid: GridLayout?

    /// Gibt die eigenen Presets zurück und welches davon aktiv ist.
    func migrated() -> (presets: [GridPreset], presetID: String) {
        var presets: [GridPreset] = []
        var edgesID = GridPreset.builtIn[0].id
        var gridID = GridPreset.builtIn[1].id
        if hasOwnEdges {
            let preset = GridPreset(name: String(localized: "My Edges"), layout: edges)
            edgesID = preset.id
            presets.append(preset)
        }
        if let grid, !grid.matches(Self.oldGrid) {
            let preset = GridPreset(name: String(localized: "My Grid"), layout: grid)
            gridID = preset.id
            presets.append(preset)
        }
        return (presets, layout == "grid" ? gridID : edgesID)
    }

    // MARK: - Ränder

    private func function(at edge: Edge) -> Function {
        let standard: [Edge: Function] = [
            .top: .macros, .left: .brightness, .right: .volume, .bottom: .media,
        ]
        return (functions ?? standard)[edge] ?? .off
    }

    private func actions(at edge: Edge) -> [MacroAction] {
        (edgeMacros?[edge] ?? macros ?? MacroAction.defaults).map(Self.translated)
    }

    private var hasOwnEdges: Bool {
        let isStandard = function(at: .top) == .macros && function(at: .left) == .brightness
            && function(at: .right) == .volume && function(at: .bottom) == .media
            && center ?? .timer == .timer
        let top = actions(at: .top), standard = MacroAction.defaults
        return !isStandard || top.count != standard.count
            || !zip(top, standard).allSatisfy { $0.matches($1) }
    }

    /// Außen herum ein Streifen von einer Zelle, ungefähr so breit wie die alten Ränder.
    private var edges: GridLayout {
        let sides = [Edge.left, .right].filter { function(at: $0) == .macros }.map { actions(at: $0).count }
        var layout = GridLayout(columns: 10, rows: (sides.max() ?? 0) > 6 ? 8 : 6)
        let (columns, rows) = (layout.columns, layout.rows)
        layout.fields = fields(at: .left, GridArea(column: 0, row: 0, rows: rows))
            + fields(at: .right, GridArea(column: columns - 1, row: 0, rows: rows))
            + fields(at: .top, GridArea(column: 1, row: 0, columns: columns - 2))
            + fields(at: .bottom, GridArea(column: 1, row: rows - 1, columns: columns - 2))
        let middle = GridArea(column: columns / 2 - 1, row: rows / 2 - 1, columns: 2, rows: 2)
        switch center ?? .timer {
        case .timer: layout.fields.append(GridField(area: middle, function: .timer))
        case .action:
            let action = centerAction ?? MacroAction(kind: .missionControl)
            layout.fields.append(GridField(area: middle, action: Self.translated(action)))
        case .off: break
        }
        return layout
    }

    private func fields(at edge: Edge, _ area: GridArea) -> [GridField] {
        let isHorizontal = area.columns > area.rows
        func slider(_ function: GridField.Function) -> [GridField] {
            [GridField(area: area, function: function, isHorizontal: isHorizontal)]
        }
        switch function(at: edge) {
        case .off: return []
        case .volume: return slider(.volume)
        case .brightness: return slider(.brightness)
        case .media: return slider(.media)
        case .macros:
            // Gleichmäßig auf ganze Zellen verteilt.
            let length = isHorizontal ? area.columns : area.rows
            let actions = actions(at: edge).prefix(length)
            return actions.enumerated().map { index, action in
                let start = index * length / actions.count
                let end = (index + 1) * length / actions.count
                var part = area
                if isHorizontal {
                    (part.column, part.columns) = (area.column + start, end - start)
                } else {
                    (part.row, part.rows) = (area.row + start, end - start)
                }
                return GridField(area: part, action: action)
            }
        }
    }

    /// Das Raster, mit dem der erweiterte Modus begann.
    private static var oldGrid: GridLayout {
        let corners = [GridCell(column: 0, row: 0), GridCell(column: 3, row: 0),
                       GridCell(column: 0, row: 2), GridCell(column: 3, row: 2)]
        return GridLayout(fields: zip(corners, MacroAction.defaults).map {
            GridField(area: GridArea(column: $0.column, row: $0.row), action: $1)
        })
    }

    /// Bis Version 1.0.4 wurden einige Namen auf Deutsch gespeichert.
    private static func translated(_ action: MacroAction) -> MacroAction {
        let titles = ["Notizen": "", "Alle Mikrofone": "All Microphones"]
        var action = action
        if let title = titles[action.customTitle] { action.customTitle = title }
        if let label = action.shortcut?.label {
            action.shortcut?.label = label.replacingOccurrences(of: "Leertaste", with: "Space")
        }
        return action
    }
}
