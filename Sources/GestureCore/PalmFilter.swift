/// Sortiert Handflächen eines Trackpads aus.
///
/// Wer einmal als Handfläche galt, bleibt es bis zum Abheben: Beim Tippen schwankt die
/// Breite, und jedes Mal wäre es sonst ein neuer Finger.
public struct PalmFilter: Sendable {
    /// Handflächen sind breiter als Finger und auch als ein flacher Daumen.
    static let width = 13.0 // mm
    /// Eine Fingerkuppe wird beim Drücken platter, gemessen etwa so viel je Gramm.
    static let widthPerGram = 0.05
    /// Nur beim Aufsetzen. Wer als Finger begann und bis zum zweiten Klick drückt, wird breiter.
    static let maximumWidth = 18.0

    private var palms: Set<Int32> = []
    private var known: Set<Int32> = []

    public init() {}

    /// `contacts` sind alle Kontakte eines Bilds. Gibt die Kennungen der Finger zurück.
    /// `active` führt gerade eine Geste aus und bleibt ein Finger, so fest er auch drückt.
    public mutating func fingers(
        in contacts: [(id: Int32, width: Double, pressure: Double)], active: Int? = nil
    ) -> Set<Int32> {
        var fingers: Set<Int32> = []
        var wide: Set<Int32> = []
        for contact in contacts {
            let pressed = Self.width + contact.pressure * Self.widthPerGram
            let limit = known.contains(contact.id) ? pressed : min(pressed, Self.maximumWidth)
            if Int(contact.id) != active, palms.contains(contact.id) || contact.width >= limit {
                wide.insert(contact.id)
            } else {
                fingers.insert(contact.id)
            }
        }
        palms = wide
        known = fingers
        return fingers
    }
}
