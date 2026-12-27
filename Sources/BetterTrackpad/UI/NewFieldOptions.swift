import SwiftUI

/// Womit neue Felder beginnen. Bestehende ändern sich nicht.
struct NewFieldOptions: View {
    @ObservedObject var settings: AppSettings
    var feed: TouchFeed

    private var defaults: Binding<FieldDefaults> { $settings.data.fieldDefaults }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("New Fields").font(.headline)
            Text("Fields you add from now on start with these settings. You can still change each one.")
                .font(.callout).foregroundStyle(.subdued)
                .fixedSize(horizontal: false, vertical: true)
            if settings.pressureMode != .off {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Starts with")
                    Picker("Starts with", selection: defaults.stage) {
                        ForEach(0...GridField.maximumLevels, id: \.self) { stage in
                            Text(PressureStages.title(stage)).tag(stage)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    if !settings.data.enabledStages.contains(settings.data.fieldDefaults.stage) {
                        Label("This stage is off under Gestures, so new fields use the next one.", systemImage: "exclamationmark.triangle.fill")
                            .font(.callout).foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Divider()
            Toggle("Run instantly", isOn: defaults.isInstant)
            Text("Reacts the moment you touch or press, without a delay and without lifting.")
                .font(.callout).foregroundStyle(.subdued)
                .fixedSize(horizontal: false, vertical: true)
            if !settings.data.fieldDefaults.isInstant { hold }
            if settings.data.pressureMode == .grams { pressure }
        }
        .toggleStyle(.checkbox)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .card()
    }

    @ViewBuilder
    private var hold: some View {
        let duration = settings.data.fieldDefaults.holdDuration
        Toggle("Also run without lifting", isOn: Binding(
            get: { duration > 0 }, set: { settings.data.fieldDefaults.holdDuration = $0 ? 3 : 0 }))
        if duration > 0 {
            HStack(spacing: 10) {
                Slider(value: Binding(
                    get: { duration },
                    set: { settings.data.fieldDefaults.holdDuration = ($0 * 2).rounded() / 2 }),
                    in: GridField.holdDurations) { Text("Hold Duration") }
                    .labelsHidden()
                Text(verbatim: DelaySlider.text(duration, digits: 1))
                    .monospacedDigit().frame(width: 48, alignment: .trailing)
            }
        }
    }

    @ViewBuilder
    private var pressure: some View {
        let grams = settings.data.fieldDefaults.minimumPressure
        Divider()
        Toggle("Own pressure point", isOn: Binding(
            get: { grams != nil },
            set: { settings.data.fieldDefaults.minimumPressure = $0 ? max(settings.data.minimumPressure, 40) : nil }))
        if let grams {
            HStack(spacing: 10) {
                Slider(value: Binding(
                    get: { grams },
                    set: { settings.data.fieldDefaults.minimumPressure = ($0 / 5).rounded() * 5 }),
                    in: AppSettings.pressures) { Text("Pressure") }
                    .labelsHidden()
                Text(verbatim: PressureSlider.text(grams)).monospacedDigit().frame(width: 48, alignment: .trailing)
            }
            PressureMeter(feed: feed, thresholds: [grams]).frame(height: PressureMeter.height)
        }
    }
}
