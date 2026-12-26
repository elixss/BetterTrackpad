/// Verteilt eine Auswahl auf das ganze Trackpad: Wo der Finger liegt, dort liegt auch
/// der Eintrag auf dem Bildschirm.
public struct ChoiceGrid: Equatable, Sendable {
    public var count: Int

    public init(count: Int) {
        self.count = count
    }

    public var columns: Int {
        switch count {
        case ...4: return 2
        case ...9: return 3
        default: return 4
        }
    }

    public var rows: Int { max((count + columns - 1) / columns, 1) }

    /// Zählt zeilenweise von oben links. `nil`, wo kein Eintrag liegt.
    func index(at touch: Touch, current: Int?, size: TrackpadSize) -> Int? {
        let x = touch.x * Double(columns), y = (1 - touch.y) * Double(rows)
        // Der aktuelle Eintrag hält etwas länger fest, sonst flackert es an den Grenzen.
        if let current, current < count {
            let marginX = 1.5 / size.width * Double(columns), marginY = 1.5 / size.height * Double(rows)
            if abs(x - Double(current % columns) - 0.5) <= 0.5 + marginX,
               abs(y - Double(current / columns) - 0.5) <= 0.5 + marginY {
                return current
            }
        }
        let column = min(max(Int(x), 0), columns - 1), row = min(max(Int(y), 0), rows - 1)
        let index = row * columns + column
        return index < count ? index : nil
    }
}
