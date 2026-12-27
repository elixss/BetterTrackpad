import AppKit
import SwiftUI

/// Fängt die Maus als echte NSView. Eine SwiftUI-Geste würde hier das Fenster
/// mitziehen, weil es sich am Hintergrund verschieben lässt.
struct MouseCatcher: NSViewRepresentable {
    var onBegan: (CGPoint) -> Void
    var onMoved: (CGPoint) -> Void
    var onEnded: () -> Void
    var onDelete: () -> Void = {}
    var onDuplicate: () -> Void = {}
    /// Die Taste ist gedrückt und die Maus hält still. Einmal je Stelle.
    var onHold: (CGPoint) -> Void = { _ in }
    /// Diese Ansicht liegt über den Feldern, deren eigene Hinweise kämen nie.
    var toolTips: [ToolTip] = []

    struct ToolTip: Equatable {
        var frame: CGRect
        var text: String
    }

    func makeNSView(context: Context) -> CatcherView { CatcherView() }

    func updateNSView(_ view: CatcherView, context: Context) {
        view.handlers = self
        view.show(toolTips)
    }

    final class CatcherView: NSView, NSViewToolTipOwner {
        var handlers: MouseCatcher?
        private var toolTips: [ToolTip] = []
        private var holdTimer: Timer?
        private var restPoint = CGPoint.zero

        static let holdDuration = 0.35
        /// Näher beieinander gilt die Maus als still.
        static let holdTolerance: CGFloat = 4

        private func waitForHold(at point: CGPoint) {
            holdTimer?.invalidate()
            restPoint = point
            let timer = Timer(timeInterval: Self.holdDuration, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.handlers?.onHold(self.restPoint)
                }
            }
            holdTimer = timer
            // Auch solange die Maustaste gedrückt ist.
            RunLoop.main.add(timer, forMode: .common)
        }

        func show(_ toolTips: [ToolTip]) {
            guard toolTips != self.toolTips else { return }
            self.toolTips = toolTips
            removeAllToolTips()
            // AppKit hält den Text nicht fest, wohl aber `toolTips`.
            for tip in toolTips { addToolTip(tip.frame, owner: self, userData: nil) }
        }

        func view(
            _ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint,
            userData: UnsafeMutableRawPointer?
        ) -> String {
            toolTips.first { $0.frame.contains(point) }?.text ?? ""
        }

        override var isFlipped: Bool { true }
        override var mouseDownCanMoveWindow: Bool { false }
        override var acceptsFirstResponder: Bool { true }

        override func mouseDown(with event: NSEvent) {
            window?.makeFirstResponder(self)
            // Gedrückt halten zeigt sonst die Einblendung mit allen Aktionen.
            MultitouchMonitor.shared.setSuspendsGestures(true, for: .mouse)
            let point = convert(event.locationInWindow, from: nil)
            handlers?.onBegan(point)
            waitForHold(at: point)
        }

        override func mouseDragged(with event: NSEvent) {
            let point = convert(event.locationInWindow, from: nil)
            handlers?.onMoved(point)
            if hypot(point.x - restPoint.x, point.y - restPoint.y) > Self.holdTolerance { waitForHold(at: point) }
        }

        override func mouseUp(with event: NSEvent) {
            holdTimer?.invalidate()
            MultitouchMonitor.shared.setSuspendsGestures(false, for: .mouse)
            handlers?.onEnded()
        }

        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            guard window?.firstResponder === self,
                  event.modifierFlags.intersection([.command, .shift, .option, .control]) == .command,
                  event.charactersIgnoringModifiers == "d"
            else { return super.performKeyEquivalent(with: event) }
            handlers?.onDuplicate()
            return true
        }

        override func keyDown(with event: NSEvent) {
            // Rückschritt und Entfernen.
            if [51, 117].contains(event.keyCode) { handlers?.onDelete() } else { super.keyDown(with: event) }
        }
    }
}

/// Eine Klickstufe eines Felds.
struct StageKey: Hashable {
    var field: UUID
    var stage: Int
}

/// Wo die Stufen gerade zu sehen sind, damit `MouseCatcher` sie trifft.
struct StageFrames: PreferenceKey {
    static let defaultValue: [StageKey: Anchor<CGRect>] = [:]

    static func reduce(value: inout [StageKey: Anchor<CGRect>], nextValue: () -> [StageKey: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

/// Ein Platz auf einer Klickstufe. Die ID gehört der Aktion, die dort liegt: So gleitet
/// sie beim Tauschen auf ihre neue Stufe, statt dort nur neu zu erscheinen.
struct StageSlot: Identifiable {
    enum ID: Hashable { case action(UUID), stage(Int) }

    var id: ID
    var stage: Int
}

extension GridField {
    func slots(_ stages: [Int]) -> [StageSlot] {
        var seen = Set<UUID>()
        return stages.map { stage in
            guard function == .action else {
                return StageSlot(id: stage == self.stage ? .action(id) : .stage(stage), stage: stage)
            }
            guard usedStages.contains(stage), seen.insert(activeActions[stage].id).inserted
            else { return StageSlot(id: .stage(stage), stage: stage) }
            return StageSlot(id: .action(activeActions[stage].id), stage: stage)
        }
    }
}

extension View {
    func stageFrame(_ key: StageKey) -> some View {
        anchorPreference(key: StageFrames.self, value: .bounds) { [key: $0] }
    }
}

/// Spürbar, sobald sich etwas gelöst oder getauscht hat.
@MainActor
func swapHaptic() {
    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
}

/// Die dunkle Fläche des Trackpads.
struct TrackpadWell: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        shape.fill(.black.opacity(0.55)).overlay(shape.strokeBorder(.white.opacity(0.14)))
    }
}
