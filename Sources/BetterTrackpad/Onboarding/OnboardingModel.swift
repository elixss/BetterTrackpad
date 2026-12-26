import AppKit
import GestureCore
import SwiftUI

@MainActor
final class OnboardingModel: ObservableObject {
    enum Step: String, CaseIterable {
        case welcome, access, login, agents, preset, mode, apps, tutorial, done
    }

    @Published private(set) var step: Step
    @Published private(set) var lessons: [TutorialLesson] = []
    @Published private(set) var lessonIndex = 0
    @Published private(set) var progress: TutorialProgress?
    @Published private(set) var isKeyHeld = false

    /// Beim Wiederholen beginnt das Tutorial erst bei der Wahl des Modus.
    let steps: [Step]
    let settings: AppSettings
    /// Schaltet das Üben ein oder aus; dabei ändert sich am Mac nichts.
    var onPractice: ((Bool) -> Void)?
    private(set) var isPracticing = false
    private var hadTouches = false

    init(settings: AppSettings, firstStep: Step) {
        self.settings = settings
        steps = Array(Step.allCases.drop { $0 != firstStep })
        step = firstStep
    }

    var isFirstStep: Bool { step == steps.first && lessonIndex == 0 }

    // MARK: - Blättern

    func next() {
        if step == .tutorial, lessonIndex + 1 < lessons.count {
            showLesson(lessonIndex + 1)
        } else if let index = steps.firstIndex(of: step), index + 1 < steps.count {
            go(to: steps[index + 1])
        }
    }

    func back() {
        if step == .tutorial, lessonIndex > 0 {
            showLesson(lessonIndex - 1)
        } else if let index = steps.firstIndex(of: step), index > 0 {
            go(to: steps[index - 1])
        }
    }

    func go(to target: Step) {
        withAnimation(.spring(duration: 0.35)) {
            step = target
            lessons = target == .tutorial ? TutorialLesson.all(for: settings.data.grid.zones()) : []
            lessonIndex = 0
            progress = lessons.first.map { TutorialProgress(lesson: $0) }
        }
        guard isPracticing != (target == .tutorial) else { return }
        isPracticing.toggle()
        onPractice?(isPracticing)
    }

    private func showLesson(_ index: Int) {
        withAnimation(.spring(duration: 0.35)) {
            lessonIndex = index
            progress = TutorialProgress(lesson: lessons[index])
        }
    }

    // MARK: - Üben

    func handle(_ event: GestureEvent) { update { $0.process(event) } }

    func touchesChanged(_ touches: [Touch]) {
        refreshKeys()
        if hadTouches, touches.isEmpty { update { $0.touchesEnded() } }
        hadTouches = !touches.isEmpty
    }

    func refreshKeys() {
        let held = MultitouchMonitor.areHeld(settings.modifierFlags)
        if held != isKeyHeld { isKeyHeld = held }
    }

    private func update(_ change: (inout TutorialProgress) -> Void) {
        guard var next = progress else { return }
        change(&next)
        guard next != progress else { return }
        withAnimation(.spring(duration: 0.25)) { progress = next }
        guard next.phase == .done else { return }
        // Von selbst weiter, damit der Finger auf dem Trackpad bleiben kann.
        let index = lessonIndex
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
            guard let self, step == .tutorial, lessonIndex == index, progress == next else { return }
            self.next()
        }
    }
}
