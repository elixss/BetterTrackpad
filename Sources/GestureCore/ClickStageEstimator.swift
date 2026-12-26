/// Bestimmt die Klickstufe des Trackpads: 0 aufgelegt, 1 erster Klick, 2 zweiter.
///
/// macOS meldet den zweiten Klick nur dem Fenster, das auch den ersten bekam. Wer sofort
/// durchdrückt, klickt aber schon, bevor unsere Fläche liegt. Nur dann entscheidet das Gewicht.
public struct ClickStageEstimator: Sendable {
    /// Gemessen bei mittlerer Klickstärke: Der erste Klick kommt bei 118 g, der zweite bei
    /// 308 bis 320 g, und er endet bei 215 g.
    public static let typicalDeepClick = 315.0
    static let plausible = 160.0...600
    /// So lange muss das Gewicht anhalten, denn beim Aufsetzen schlägt es kurz aus.
    static let settleDuration = 0.03
    /// Erst deutlich darunter ist der zweite Klick vorbei.
    static let hysteresis = 0.68

    /// Ab diesem Gewicht kommt der zweite Klick. Lernt aus jedem gemeldeten.
    public private(set) var deepClick: Double
    private var reported = 0
    private var isOwned = false
    private var weight = 0.0
    private var heavySince: Double?
    private var isDeep = false

    public init(deepClick: Double = typicalDeepClick) {
        self.deepClick = Self.plausible.contains(deepClick) ? deepClick : Self.typicalDeepClick
    }

    /// `isOwned`: Unser Fenster hat auch den ersten Klick bekommen, die Angabe ist also vollständig.
    public mutating func report(_ stage: Int, isOwned: Bool) {
        if stage == 2, reported < 2 { learn() }
        reported = stage
        self.isOwned = isOwned && stage > 0
    }

    /// Gerade kam der zweite Klick.
    private mutating func learn() {
        guard Self.plausible.contains(weight) else { return }
        // Wer schnell drückt, ist bei der Meldung schon darüber. Kleinere Werte sind genauer.
        deepClick += (weight - deepClick) * (weight < deepClick ? 0.5 : 0.1)
    }

    /// Für jedes Bild des Trackpads aufrufen.
    public mutating func stage(isClicked: Bool, weight: Double, time: Double) -> Int {
        self.weight = weight
        guard isClicked else {
            (reported, isOwned, heavySince, isDeep) = (0, false, nil, false)
            return 0
        }
        guard !isOwned else { return max(reported, 1) }
        if weight < deepClick * (isDeep ? Self.hysteresis : 1) {
            (heavySince, isDeep) = (nil, false)
        } else {
            let since = heavySince ?? time
            heavySince = since
            if time - since >= Self.settleDuration { isDeep = true }
        }
        return max(reported, isDeep ? 2 : 1)
    }
}
