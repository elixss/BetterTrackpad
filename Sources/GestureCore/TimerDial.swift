/// Rechnet eine Bewegung in eine Dauer um: hoch sind Stunden,
/// rechts Minuten. Beide Achsen zählen unabhängig, schräg stellt also beides zugleich.
struct TimerDial {
    static let minutesPerStep = 5
    static let maxHours = 12
    static let millimetersPerHour = 6.0
    static let millimetersPerMinuteStep = 4.5
    /// So weit (in Stufen) muss der Finger hinter eine Stufe zurück, bevor sie wegfällt.
    private static let hysteresis = 0.35

    private(set) var hours = 0
    private var minuteSteps = 0
    // In Stufen, stufenlos und auf den Bereich begrenzt: Am Anschlag reagiert
    // die Gegenrichtung sofort.
    private var up = 0.0
    private var right = 0.0

    var minutes: Int { minuteSteps * Self.minutesPerStep }

    /// Nimmt den Weg in Millimetern. Gibt `true` zurück, wenn sich die Dauer geändert hat.
    mutating func move(right dx: Double, up dy: Double) -> Bool {
        let maxMinuteSteps = 60 / Self.minutesPerStep - 1
        right = min(max(right + dx / Self.millimetersPerMinuteStep, 0), Double(maxMinuteSteps))
        up = min(max(up + dy / Self.millimetersPerHour, 0), Double(Self.maxHours))
        let old = (hours, minuteSteps)
        hours = Self.step(at: up, current: hours)
        minuteSteps = Self.step(at: right, current: minuteSteps)
        return old != (hours, minuteSteps)
    }

    private static func step(at position: Double, current: Int) -> Int {
        let reached = Int(position + 1e-6)
        if reached > current { return reached }
        return min(current, Int(position + hysteresis))
    }
}
