/// Bestimmt die Klickstufe des Trackpads: 0 aufgelegt, 1 erster Klick, 2 zweiter.
///
/// macOS meldet den zweiten Klick nur dem Fenster, das auch den ersten bekam. Wer sofort
/// durchdrückt, klickt aber schon, bevor unsere Fläche liegt. Nur dann entscheidet das Gewicht.
public struct ClickStageEstimator: Sendable {
    /// Gemessen bei mittlerer Klickstärke: Der erste Klick kommt bei 118 g, der zweite bei
    /// 291 bis 320 g, und er endet bei 215 g.
    public static let typicalDeepClick = 305.0
    static let plausible = 160.0...600
    /// So lange muss das Gewicht anhalten, denn beim Aufsetzen schlägt es kurz aus.
    static let settleDuration = 0.03
    /// Erst deutlich darunter ist der zweite Klick vorbei.
    static let hysteresis = 0.68
    /// Bleibt die Meldung trotz viel mehr Gewicht so lange aus, kommt sie nicht mehr.
    static let missingReport = (factor: 1.3, duration: 0.15)
    static let samples = (minimum: 3, maximum: 8)
    /// So lange zurück reicht das gemerkte Gewicht.
    static let historyDuration = 0.5

    /// Ab diesem Gewicht kommt der zweite Klick. Lernt aus jedem gemeldeten.
    public private(set) var deepClick: Double
    private var reported = 0
    private var isOwned = false
    private var history: [(time: Double, weight: Double)] = []
    private var learned: [Double] = []
    private var heavySince: Double?
    private var isDeep = false

    public init(deepClick: Double = typicalDeepClick) {
        self.deepClick = Self.plausible.contains(deepClick) ? deepClick : Self.typicalDeepClick
    }

    /// `isOwned`: Unser Fenster hat auch den ersten Klick bekommen, die Angabe ist also vollständig.
    /// `time` ist der Zeitpunkt des Klicks, nach derselben Uhr wie in `stage`.
    public mutating func report(_ stage: Int, isOwned: Bool, time: Double) {
        if stage == 2, reported < 2 { learn(at: time) }
        reported = stage
        self.isOwned = isOwned && stage > 0
    }

    /// Die Meldung kommt später an als der Klick. Wer schnell drückt, ist dann schon weit darüber.
    private mutating func learn(at time: Double) {
        guard let weight = history.min(by: { abs($0.time - time) < abs($1.time - time) })?.weight,
              Self.plausible.contains(weight)
        else { return }
        learned = (learned + [weight]).suffix(Self.samples.maximum)
        guard learned.count >= Self.samples.minimum else { return }
        // Zwischen zwei Bildern steigt das Gewicht weiter. Kleinere Werte sind deshalb genauer.
        deepClick = learned.sorted()[learned.count / 4]
    }

    /// Für jedes Bild des Trackpads aufrufen.
    public mutating func stage(isClicked: Bool, weight: Double, time: Double) -> Int {
        history.removeAll { time - $0.time > Self.historyDuration }
        history.append((time, weight))
        guard isClicked else {
            (reported, isOwned, heavySince, isDeep) = (0, false, nil, false)
            return 0
        }
        if isOwned, reported == 2 {
            (heavySince, isDeep) = (nil, false)
            return 2
        }
        let limit = deepClick * (isOwned ? Self.missingReport.factor : 1)
        if weight < (isDeep ? deepClick * Self.hysteresis : limit) {
            (heavySince, isDeep) = (nil, false)
        } else {
            let since = heavySince ?? time
            heavySince = since
            if time - since >= (isOwned ? Self.missingReport.duration : Self.settleDuration) { isDeep = true }
        }
        return max(reported, isDeep ? 2 : 1)
    }
}
