import GestureCore
import SwiftUI

/// Das Hauptfenster: Trackpad mit Feldern, Druckstufen und Presets. Alles Allgemeine steht
/// in `SettingsView`.
struct EditorView: View {
    static let size = NSSize(width: 940, height: 780)

    @ObservedObject var settings: AppSettings
    @ObservedObject var model: SettingsModel
    var openSettings: () -> Void
    var showTutorial: () -> Void
    var test: (MacroAction) -> Void
    @State private var field: UUID?
    @State private var stage = 0

    var body: some View {
        VStack(spacing: 16) {
            header
            if !model.isTrusted { permissionCard }
            HStack(alignment: .top, spacing: 16) {
                VStack(spacing: 12) {
                    GridEditor(
                        settings: settings, size: MultitouchMonitor.shared.trackpadSize,
                        feed: model.feed, selection: $field, stage: $stage)
                    // Zuerst das Trackpad in voller Breite, die Karte darunter bekommt den Rest.
                    .layoutPriority(1)
                    gridSize
                    if settings.pressureMode != .off {
                        PressureStages(settings: settings, feed: model.feed, selection: field, stage: $stage)
                    } else {
                        Spacer(minLength: 0)
                    }
                }
                .frame(width: 560)
                Inspector(settings: settings, selection: $field, stage: $stage, test: test)
            }
        }
        .padding([.horizontal, .bottom], 20)
        .padding(.top, 4)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
        .windowStyle(settings)
        .onChange(of: field) {
            stage = settings.data.grid.fields.first { $0.id == field }?.usedStages.first ?? 0
        }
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
            Button(action: showTutorial) {
                Label("Tutorial", systemImage: "graduationcap.fill")
            }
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

    private var permissionCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "hand.raised.fill").font(.title2).foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("Allow Accessibility access").font(.headline)
                Text("Needed to hold the pointer still during gestures and to send keyboard shortcuts.")
                    .font(.callout).foregroundStyle(.subdued)
            }
            Spacer()
            Button("Allow…") { model.requestAccess() }.cardButton(prominent: true)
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
