/// Lässt einen Regler auf festen Stufen einrasten, standardmäßig alle 5 %.
public struct DetentTracker {
    private let steps: Double
    /// Letzte Stufe, oder der krumme Startwert, solange noch nichts eingerastet ist.
    private var last: Double

    public init(value: Double, steps: Int = 20) {
        self.steps = Double(steps)
        let position = value * self.steps
        // Geräte runden Werte leicht; fast auf einer Stufe gilt als eingerastet.
        last = abs(position - position.rounded()) < 0.15 ? position.rounded() : position
    }

    /// Nimmt den stufenlosen Wert und gibt die neue Stufe zurück, sobald eine erreicht
    /// ist. Zittert der Finger zwischen zwei Stufen, springt der Wert nicht hin und her.
    public mutating func update(_ value: Double) -> Double? {
        let position = value * steps
        let nearest = position.rounded()
        guard nearest != last, (nearest > last) == (position > last) else { return nil }
        // Bei schnellem Wischen liegen zwischen zwei Messungen mehrere Stufen.
        guard abs(position - nearest) < 0.35 || abs(nearest - last) > 1 else { return nil }
        last = nearest
        return nearest / steps
    }
}
