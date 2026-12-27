import GestureCore
import SwiftUI

/// Das Hauptfenster, wahlweise mit dem Tutorial und seinem Übungs-Preset.
struct EditorWindow: View {
    var settings: AppSettings
    var model: SettingsModel
    @ObservedObject var state: EditorState
    @ObservedObject var updater: Updater
    var openSettings: () -> Void
    var practiceGestures: () -> Void
    var test: (MacroAction) -> Void

    private var dismissOffer: (() -> Void)? {
        state.offersTutorial ? { state.dismissOffer() } : nil
    }

    var body: some View {
        if let tutorial = state.tutorial {
            TutorialEditor(tutorial: tutorial, model: model, end: { state.endTutorial() }, test: test)
                .transition(.opacity)
        } else {
            EditorView(
                settings: settings, model: model, openSettings: openSettings,
                showTutorial: practiceGestures, learnEditor: { state.startTutorial(settings.data) },
                dismissOffer: dismissOffer, newVersion: updater.available, update: { updater.check() },
                showAccessInfo: { state.showsAccessInfo = true },
                dismissAccess: state.offersAccess ? { state.dismissAccess() } : nil,
                test: test)
                .transition(.opacity)
                .sheet(isPresented: $state.showsAccessInfo) {
                    AccessInfoSheet(settings: settings, model: model) { state.showsAccessInfo = false }
                }
        }
    }
}

private struct AccessInfoSheet: View {
    var settings: AppSettings
    @ObservedObject var model: SettingsModel
    var close: () -> Void

    var body: some View {
        AccessInfo(isGranted: model.isTrusted, allow: { close(); model.requestAccess() }, close: close)
            .environment(\.glassTransparency, settings.data.transparency)
    }
}

private struct TutorialEditor: View {
    @ObservedObject var tutorial: EditorTutorial
    var model: SettingsModel
    var end: () -> Void
    var test: (MacroAction) -> Void

    var body: some View {
        EditorView(
            settings: tutorial.settings, model: model, openSettings: {}, showTutorial: {},
            tutorial: tutorial, tutorialStep: tutorial.step, tutorialField: tutorial.fieldID,
            tutorialGuide: tutorial.guide, tutorialTarget: tutorial.isDone ? nil : tutorial.step,
            endTutorial: end, test: test)
    }
}

/// Das Hauptfenster: Trackpad mit Feldern, Druckstufen und Presets. Alles Allgemeine steht
/// in `SettingsView`.
struct EditorView: View {
    static let size = NSSize(width: 940, height: 780)

    @ObservedObject var settings: AppSettings
    @ObservedObject var model: SettingsModel
    var openSettings: () -> Void
    var showTutorial: () -> Void
    var learnEditor: () -> Void = {}
    /// Gesetzt, solange die Einladung zum Tutorial zu sehen ist.
    var dismissOffer: (() -> Void)?
    /// Gesetzt, solange auf ein Update hingewiesen wird.
    var newVersion: String?
    var update: () -> Void = {}
    var showAccessInfo: () -> Void = {}
    /// Gesetzt, solange die Karte zum Recht nicht weggeklickt wurde.
    var dismissAccess: (() -> Void)?
    var tutorial: EditorTutorial?
    /// Als Werte, denn an der bloßen Referenz erkennt SwiftUI keinen neuen Schritt.
    var tutorialStep: EditorTutorial.Step?
    var tutorialField: UUID?
    var tutorialGuide: EditorTutorial.Guide?
    /// Der Schritt, dessen Bedienelement markiert ist.
    var tutorialTarget: EditorTutorial.Step?
    var endTutorial: () -> Void = {}
    var test: (MacroAction) -> Void
    @State private var field: UUID?
    @State private var stage = 0

    var body: some View {
        VStack(spacing: 16) {
            if let tutorial {
                EditorTutorialBar(tutorial: tutorial, end: endTutorial)
            } else {
                header
                if let newVersion {
                    updateCard(newVersion)
                } else if let dismissAccess, needsAccess {
                    AccessCard(showInfo: showAccessInfo, allow: { model.requestAccess() }, dismiss: dismissAccess)
                } else if let dismissOffer {
                    EditorTutorialOffer(start: learnEditor, dismiss: dismissOffer)
                }
            }
            HStack(alignment: .top, spacing: 16) {
                VStack(spacing: 12) {
                    GridEditor(
                        settings: settings, size: MultitouchMonitor.shared.trackpadSize,
                        feed: model.feed, selection: $field, stage: $stage)
                    // Zuerst das Trackpad in voller Breite, die Karte darunter bekommt den Rest.
                    .overlay {
                        if let tutorialGuide {
                            EditorTutorialGuide(guide: tutorialGuide, layout: settings.data.grid)
                        }
                    }
                    .layoutPriority(1)
                    .modifier(focus(on: .grid))
                    gridSize.modifier(focus(on: nil))
                    if settings.pressureMode != .off {
                        PressureStages(settings: settings, feed: model.feed, selection: field, stage: $stage)
                            .modifier(focus(on: .stages))
                    } else {
                        Spacer(minLength: 0)
                    }
                }
                .frame(width: 560)
                Inspector(settings: settings, selection: $field, stage: $stage, isPractice: tutorial != nil, test: test)
                    .modifier(focus(on: .inspector))
            }
        }
        .padding([.horizontal, .bottom], 20)
        .padding(.top, 4)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
        .blur(radius: isIntro ? 14 : 0)
        .allowsHitTesting(!isIntro)
        .accessibilityHidden(isIntro)
        .overlay {
            if isIntro, let tutorial {
                EditorTutorialIntro(feed: model.feed, tutorial: tutorial, end: endTutorial).transition(.opacity)
            }
        }
        .environment(\.tutorialTarget, tutorialTarget)
        .environment(\.showAccessInfo, model.isTrusted || tutorial != nil ? nil : showAccessInfo)
        .windowStyle(settings)
        .onChange(of: field) {
            stage = settings.data.grid.fields.first { $0.id == field }?.occupiedStages.first ?? 0
        }
        .onChange(of: tutorialStep) { if let tutorialField { field = tutorialField } }
        .onChange(of: tutorialField) { if let tutorialField { field = tutorialField } }
    }

    private var needsAccess: Bool {
        !model.isTrusted && settings.data.activeActions.contains { $0.kind.needsPermission }
    }

    /// Die Einführung liegt über dem ganzen Fenster.
    private var isIntro: Bool { tutorialStep == .intro }

    private func focus(on part: EditorTutorial.Part?) -> TutorialFocus {
        TutorialFocus(isActive: tutorialStep.map { $0 == .finished || $0.part == part } ?? true)
    }

    private var header: some View {
        HStack(spacing: 12) {
            GlassBadge(symbol: "rectangle.and.hand.point.up.left.filled", tint: .accentColor, size: 42)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(verbatim: "Better Trackpad").font(.title2.bold())
                    MaturityBadge(text: "Beta", tint: .orange)
                }
                Text(status).font(.callout).foregroundStyle(.subdued)
            }
            Spacer()
            Menu {
                Button("Learn the Editor", systemImage: "rectangle.split.3x3", action: learnEditor)
                Button("Learn the Gestures", systemImage: "hand.point.up.left", action: showTutorial)
            } label: {
                Label("Tutorial", systemImage: "graduationcap.fill")
            }
            .menuIndicator(.hidden)
            .fixedSize()
            .glassButton()
            .controlSize(.large)
            Button(action: openSettings) {
                Label("Settings", systemImage: "gearshape.fill")
            }
            .glassButton()
            .controlSize(.large)
            Toggle("Enabled", isOn: $settings.data.isEnabled)
                .toggleStyle(.switch)
                .controlSize(.large)
        }
    }

    private var status: String {
        if !settings.data.isEnabled { return String(localized: "Paused") }
        if !model.hasTrackpad { return String(localized: "No trackpad found") }
        if settings.data.activation == .rest {
            if settings.needsPressure { return String(localized: "Press a field until it clicks") }
            return String(localized: "Rest a finger on a field until it clicks")
        }
        let keys = ModifierKey.allCases.filter(settings.data.modifiers.contains).map(\.title)
            .joined(separator: " + ")
        if settings.needsPressure { return String(localized: "Hold and press a field: \(keys)") }
        return String(localized: "Hold and touch a field: \(keys)")
    }

    private func updateCard(_ version: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.down.circle.fill").font(.title2).foregroundStyle(.green)
            Text("Version \(version) is available").font(.headline)
            Spacer()
            Button("Update…", action: update).cardButton(prominent: true)
        }
        .padding(14)
        .card(cornerRadius: 20)
    }

    private var gridSize: some View {
        HStack(spacing: 20) {
            Label {
                Text(verbatim: settings.data.preset.name).lineLimit(1)
            } icon: {
                Image(systemName: settings.data.preset.isBuiltIn ? "square.stack.3d.up" : "person.crop.circle")
            }
            .font(.headline)
            .help(settings.data.preset.isBuiltIn
                ? Text("Editing this preset adds a copy to My Presets.")
                : Text(verbatim: settings.data.preset.name))
            Spacer(minLength: 0)
            stepper("Columns", $settings.data.grid.columns, settings.data.grid.allowedColumns)
            stepper("Rows", $settings.data.grid.rows, settings.data.grid.allowedRows)
        }
    }

    /// Kleiner als die belegten Felder lässt sich das Raster nicht einstellen.
    private func stepper(
        _ title: LocalizedStringKey, _ value: Binding<Int>, _ range: ClosedRange<Int>
    ) -> some View {
        Stepper(value: value, in: range) {
            HStack(spacing: 5) {
                Text(title)
                Text(verbatim: "\(value.wrappedValue)").monospacedDigit().bold()
            }
        }
        .fixedSize()
    }
}

/// Im Tutorial tritt alles zurück, was gerade nicht dran ist, und lässt sich nicht bedienen.
private struct TutorialFocus: ViewModifier {
    var isActive: Bool

    func body(content: Content) -> some View {
        content.opacity(isActive ? 1 : 0.35).allowsHitTesting(isActive)
    }
}

extension View {
    /// Hintergrund und Farben, die alle Fenster gemeinsam haben.
    func windowStyle(_ settings: AppSettings) -> some View {
        background(WindowBackdrop().ignoresSafeArea())
            // Fest, denn Glas schaltet die Standardfarbe vor hellem Hintergrund auf Schwarz.
            .foregroundStyle(.white)
            .environment(\.glassTransparency, settings.data.transparency)
            .preferredColorScheme(.dark)
    }
}
