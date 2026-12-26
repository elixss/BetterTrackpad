import AppKit

/// Ordnet das vorderste Fenster an. Braucht die Berechtigung „Bedienungshilfen“.
@MainActor
enum WindowTiler {
    enum Position {
        case leftHalf, rightHalf, fill, center
    }

    /// `false`, wenn es kein Fenster gibt oder es sich nicht bewegen lässt.
    static func move(to position: Position) -> Bool {
        guard let app = NSWorkspace.shared.frontmostApplication else { return false }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
                element, kAXFocusedWindowAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID()
        else { return false }
        let window = focused as! AXUIElement
        guard let frame = frame(of: window), let primary = NSScreen.screens.first else { return false }

        // Bedienungshilfen zählen von oben, AppKit von unten.
        let flip = primary.frame.maxY
        let middle = CGPoint(x: frame.midX, y: flip - frame.midY)
        let screen = NSScreen.screens.first { $0.frame.contains(middle) } ?? primary
        let area = screen.visibleFrame
        var target = CGRect(x: area.minX, y: flip - area.maxY, width: area.width, height: area.height)
        switch position {
        case .leftHalf:
            target.size.width /= 2
        case .rightHalf:
            target.size.width /= 2
            target.origin.x += target.width
        case .fill:
            break
        case .center:
            target = CGRect(
                x: target.midX - frame.width / 2, y: target.midY - frame.height / 2,
                width: frame.width, height: frame.height)
        }

        // Größe zweimal: Vor dem Verschieben kann der alte Platz sie noch begrenzen.
        set(window, kAXSizeAttribute, .cgSize, target.size)
        let moved = set(window, kAXPositionAttribute, .cgPoint, target.origin)
        set(window, kAXSizeAttribute, .cgSize, target.size)
        return moved
    }

    private static func frame(of window: AXUIElement) -> CGRect? {
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard read(window, kAXPositionAttribute, .cgPoint, &origin),
              read(window, kAXSizeAttribute, .cgSize, &size)
        else { return nil }
        return CGRect(origin: origin, size: size)
    }

    private static func read<T>(
        _ window: AXUIElement, _ attribute: String, _ type: AXValueType, _ result: inout T
    ) -> Bool {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, attribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXValueGetTypeID()
        else { return false }
        return AXValueGetValue(value as! AXValue, type, &result)
    }

    @discardableResult
    private static func set<T>(
        _ window: AXUIElement, _ attribute: String, _ type: AXValueType, _ value: T
    ) -> Bool {
        var value = value
        guard let boxed = AXValueCreate(type, &value) else { return false }
        return AXUIElementSetAttributeValue(window, attribute as CFString, boxed) == .success
    }
}
