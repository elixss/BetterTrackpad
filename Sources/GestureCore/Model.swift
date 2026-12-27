import Foundation

public enum SliderFunction: String, Codable, CaseIterable, Sendable {
    case volume, brightness, media
}

/// Ein Feld auf dem Trackpad.
public struct GridZone: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case slider(SliderFunction, isHorizontal: Bool)
        case action
        /// Öffnet eine Auswahl, siehe `EngineConfig.choices`.
        case chooser
        case timer

        /// Hier endet eine Geste, die über mehrere Aktionen schiebt.
        var isTarget: Bool { self == .action || self == .chooser }
    }

    /// Lage in 0...1, Ursprung unten links wie bei `Touch`.
    public var x: ClosedRange<Double>
    public var y: ClosedRange<Double>
    public var kind: Kind
    /// So fest muss ein Finger drücken, damit eine Geste beginnt. Danach darf
    /// er wieder leicht aufliegen. 0 heißt: Berühren genügt.
    public var minimumPressure: Double
    /// Ab diesem Druck gilt die nächste Stufe einer Aktion, aufsteigend.
    public var levels: [Double]
    /// Stufen, auf denen nichts liegt. 0 ist das Auflegen; fehlt es, beginnt erst der Klick eine Geste.
    public var emptyLevels: Set<Int>
    /// Nach so vielen Sekunden Halten läuft eine Aktion auch ohne Abheben. `nil`: nie.
    public var holdDuration: Double?
    /// Löst schon beim Berühren oder Drücken aus, ohne Wartezeit und ohne Abheben. Hat eine
    /// Aktion mehrere Stufen, gilt das für die festeste. Ein Regler beginnt damit sofort.
    public var isInstant: Bool

    public init(
        x: ClosedRange<Double>, y: ClosedRange<Double>, kind: Kind,
        minimumPressure: Double = 0, levels: [Double] = [], emptyLevels: Set<Int> = [],
        holdDuration: Double? = nil, isInstant: Bool = false
    ) {
        self.x = x
        self.y = y
        self.kind = kind
        self.minimumPressure = minimumPressure
        self.levels = levels
        self.emptyLevels = emptyLevels
        self.holdDuration = holdDuration
        self.isInstant = isInstant
    }

    /// `margin` vergrößert das Feld, in Anteilen der Breite und Höhe.
    func contains(_ touch: Touch, marginX: Double = 0, marginY: Double = 0) -> Bool {
        touch.x >= x.lowerBound - marginX && touch.x <= x.upperBound + marginX
            && touch.y >= y.lowerBound - marginY && touch.y <= y.upperBound + marginY
    }

    /// Innen liegen Finger auch beim Lesen, am Rand kaum.
    var touchesBorder: Bool {
        let tolerance = 1e-6
        return x.lowerBound < tolerance || y.lowerBound < tolerance
            || x.upperBound > 1 - tolerance || y.upperBound > 1 - tolerance
    }
}

/// Wie eine Geste beginnt.
public enum Activation: String, Codable, CaseIterable, Sendable {
    /// Taste halten und Feld berühren.
    case key
    /// Ohne Taste: Finger kurz still liegen lassen.
    case rest
}

/// Ein Finger auf dem Trackpad. Koordinaten 0...1, Ursprung unten links.
public struct Touch: Equatable, Sendable {
    public var id: Int
    public var x: Double
    public var y: Double
    /// Druck in derselben Einheit wie die Schwellen der Felder: die Klickstufe oder Gramm.
    public var pressure: Double
    /// Immer in Gramm, auch wenn die Schwellen Klickstufen sind.
    public var weight: Double

    public init(id: Int, x: Double, y: Double, pressure: Double = 0, weight: Double? = nil) {
        self.id = id
        self.x = x
        self.y = y
        self.pressure = pressure
        self.weight = weight ?? pressure
    }
}

public struct EngineConfig: Equatable, Sendable {
    public var grid: [GridZone]
    public var choices: ChoiceGrid
    public var sensitivity: Double
    public var activation: Activation
    /// Sekunden, die ein Finger ohne Taste still liegen muss.
    public var restDuration: Double
    /// So fest muss man an einer leeren Stelle drücken, um alle Aktionen zu sehen.
    /// `nil` schaltet das aus.
    public var browsePressure: Double?
    /// So schwer muss ein Finger auf einem Feld liegen, damit er zählt, in Gramm.
    public var minimumWeight: Double
    /// Bloßes Auflegen tut nichts, erst der erste Klick beginnt eine Geste.
    public var startsWithClick: Bool
    /// Sekunden, die man auf einem Regler oder einem Feld ohne passende Stufe bleiben muss,
    /// wenn man dorthin geschoben hat.
    public var pendingDuration: Double
    /// Sekunden zwischen dem Klick, der eine Geste beginnt, und ihrem Beginn.
    public var pressDelay: Double
    /// Auf Feldern mit einer Aktion zählt ein gedrückter Finger auch als aufgelegter. Nur, wenn
    /// `Touch.pressure` die Klickstufe ist.
    public var allowsClicks: Bool

    public init(
        grid: [GridZone],
        choices: ChoiceGrid = ChoiceGrid(count: 0),
        sensitivity: Double = 1,
        activation: Activation = .key,
        restDuration: Double = GestureEngine.keyRestDuration,
        browsePressure: Double? = nil,
        minimumWeight: Double = 0,
        startsWithClick: Bool = false,
        pendingDuration: Double = GestureEngine.standardPendingDuration,
        pressDelay: Double = 0,
        allowsClicks: Bool = false
    ) {
        self.grid = grid
        self.choices = choices
        self.sensitivity = sensitivity
        self.activation = activation
        self.restDuration = restDuration
        self.browsePressure = browsePressure
        self.minimumWeight = minimumWeight
        self.startsWithClick = startsWithClick
        self.pendingDuration = pendingDuration
        self.pressDelay = pressDelay
        self.allowsClicks = allowsClicks
    }
}

public struct TrackpadSize: Equatable, Sendable {
    public var width: Double
    public var height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }

    public static let fallback = TrackpadSize(width: 125, height: 80)
}

/// Felder stehen hier als Index in `EngineConfig.grid`.
public enum GestureEvent: Equatable, Sendable {
    /// Mit `startsWithClick`: Der Finger liegt still auf einem Feld, ein Klick begänne jetzt
    /// eine Geste. Endet mit deren Beginn oder mit `clickDismissed`.
    case clickExpected
    case clickDismissed
    /// Der Finger lag lange genug still; ab jetzt zählt die Bewegung.
    case armed
    case sliderBegan(SliderFunction)
    /// Weg seit Gestenbeginn; 1 entspricht dem ganzen Regelbereich.
    case sliderChanged(SliderFunction, travel: Double)
    case sliderEnded(SliderFunction, travel: Double)
    /// Der Finger liegt auf einer Aktion; Loslassen löst sie aus.
    case actionBegan(Int)
    /// Zu einer anderen Aktion geschoben. `nil` heißt: Loslassen tut nichts.
    case actionChanged(Int?)
    /// Fester oder leichter gedrückt; 0 ist die einfache Aktion. Gilt bis zur nächsten
    /// Änderung, auch wenn der Finger auf ein anderes Feld schiebt.
    case actionPressed(level: Int)
    /// Wer so lange weiter hält, löst die gewählte Aktion aus. `nil`: Nur Abheben zählt.
    case actionHolding(Double?)
    /// Liegt still auf einem Feld, das sich nicht direkt wählen lässt, etwa einem Regler. Nach
    /// `EngineConfig.pendingDuration` beginnt es trotzdem. `nil`: doch nicht.
    case actionPending(Int?)
    /// An einer leeren Stelle gedrückt gehalten: Alle Aktionen stehen zur Wahl. Danach
    /// folgen dieselben Ereignisse wie nach `actionBegan`.
    case browseBegan
    case actionCommitted(Int)
    case actionCancelled
    /// Sofort ausgelöst, siehe `GridZone.isInstant`. Der Finger liegt noch.
    case actionTriggered(Int, level: Int)
    /// Nach `actionTriggered` sind alle Finger weg.
    case actionReleased
    /// Die Auswahl ist offen, der Finger liegt noch.
    case chooserBegan
    /// `nil` heißt: Loslassen schließt sie wieder.
    case chooserChanged(Int?)
    case chooserCommitted(Int)
    /// Losgelassen, ohne zu schieben: Die Auswahl bleibt offen.
    case chooserOpened
    case chooserCancelled
    case timerBegan
    case timerChanged(hours: Int, minutes: Int)
    case timerCommitted(hours: Int, minutes: Int)
    case timerCancelled
}
