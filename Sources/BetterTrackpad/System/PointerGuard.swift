import ApplicationServices

/// Hält während einer Geste und ihrer Aktion den Mauszeiger fest und schluckt Klicks.
/// Der Event-Tap ist nur so lange eingeschaltet. Ohne das Recht dafür gibt es keinen, dann
/// setzt ein Zeitgeber den Zeiger zurück, und nur `ClickShield` fängt Klicks ab.
final class PointerGuard {
    /// Klicks gehen an `ClickShield`, das sie auswertet.
    var passesClicks = false
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var anchor = CGPoint.zero
    private var engaged = false
    var isEngaged: Bool { engaged }
    private var holdTimer: Timer?
    private var swallowedButtons: Set<Int64> = []

    func engage() {
        guard !engaged else { return }
        if tap == nil, AXIsProcessTrusted() { createTap() }
        engaged = true
        swallowedButtons = []
        anchor = CGEvent(source: nil)?.location ?? .zero
        CGAssociateMouseAndMouseCursorPosition(0)
        if let tap { return CGEvent.tapEnable(tap: tap, enable: true) }
        let timer = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] _ in self?.hold() }
        RunLoop.main.add(timer, forMode: .common)
        holdTimer = timer
    }

    private func hold() {
        guard engaged, let location = CGEvent(source: nil)?.location, location != anchor else { return }
        CGWarpMouseCursorPosition(anchor)
    }

    func release() {
        guard engaged else { return }
        engaged = false
        holdTimer?.invalidate()
        holdTimer = nil
        CGWarpMouseCursorPosition(anchor)
        CGAssociateMouseAndMouseCursorPosition(1)
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
    }

    /// Entfernt den Tap, etwa wenn die Berechtigung entzogen wurde.
    func invalidate() {
        release()
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        source = nil
        tap = nil
    }

    private func createTap() {
        let types: [CGEventType] = [
            .mouseMoved, .scrollWheel,
            .leftMouseDown, .leftMouseUp, .leftMouseDragged,
            .rightMouseDown, .rightMouseUp, .rightMouseDragged,
            .otherMouseDown, .otherMouseUp, .otherMouseDragged,
        ]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << CGEventMask($1.rawValue)) }
        tap = CGEvent.tapCreate(
            tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, info in
                guard let info else { return Unmanaged.passUnretained(event) }
                return Unmanaged<PointerGuard>.fromOpaque(info).takeUnretainedValue()
                    .handle(type, event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque())
        guard let tap else { return }
        CGEvent.tapEnable(tap: tap, enable: false)
        source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        let button = event.getIntegerValueField(.mouseEventButtonNumber)
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if engaged, let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            if passesClicks { return Unmanaged.passUnretained(event) }
            swallowedButtons.insert(button)
            return nil
        case .leftMouseUp, .rightMouseUp, .otherMouseUp:
            // Wurde vor der Geste gedrückt, muss das Loslassen bei der App ankommen.
            return swallowedButtons.remove(button) == nil ? Unmanaged.passUnretained(event) : nil
        case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            if event.location != anchor { CGWarpMouseCursorPosition(anchor) }
            return nil
        default:
            return nil
        }
    }
}
