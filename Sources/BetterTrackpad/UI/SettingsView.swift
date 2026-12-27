import GestureCore
import SwiftUI

/// Was für alle Presets gilt. Raster und Felder stehen in `EditorView`.
struct SettingsView: View {
    static let size = NSSize(width: 780, height: 760)

    @ObservedObject var settings: AppSettings
    @ObservedObject var model: SettingsModel
    @ObservedObject var updater: Updater
    @State private var tab = Tab.gestures
    @AppStorage("keepsShortRest") private var keepsShortRest = false

    private enum Tab { case gestures, fields, app, agents }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                GlassBadge(symbol: "gearshape.fill", tint: .gray, size: 42)
                Text("Settings").font(.title2.bold())
                Spacer()
                Picker("View", selection: $tab) {
                    Text("Gestures").tag(Tab.gestures)
                    Text("New Fields").tag(Tab.fields)
                    Text("App").tag(Tab.app)
                    Text("Agents").tag(Tab.agents)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            switch tab {
            case .gestures:
                ModeCards(settings: settings)
                HStack(alignment: .top, spacing: 16) {
                    gestureCard
                    if MultitouchMonitor.shared.sensesPressure { pressureCard }
                }
            case .fields:
                NewFieldOptions(settings: settings, feed: model.feed)
                Spacer(minLength: 0)
            case .app:
                appCard
                updateCard
                card("Apps Without Gestures", fillsHeight: false) {
                    caption("Nothing happens on your trackpad while one of these apps is in front.")
                    ExcludedApps(settings: settings)
                }
            case .agents:
                AgentOptions(settings: settings)
                Spacer(minLength: 0)
            }
        }
        .padding([.horizontal, .bottom], 20)
        .padding(.top, 4)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
        .windowStyle(settings)
    }

    private var gestureCard: some View {
        card("Gestures") {
            if settings.data.activation == .key {
                row("Hold Key") { ModifierPicker(settings: settings) }
            }
            if settings.data.activation == .rest || settings.pressureMode != .off {
                row("Delay") { DelaySlider(settings: settings) }
            }
            if settings.data.hasShortRest, !keepsShortRest { shortRestWarning }
            if settings.data.pressureMode != .grams { restOptions }
            row("Slider Speed") {
                Slider(value: $settings.data.sensitivity, in: 0.4...2) { Text("Slider Speed") }.labelsHidden()
                percent(settings.data.sensitivity)
            }
            .help("How far volume, brightness and media move when you slide.")
            row("Hold to Start") {
                Slider(value: Binding(
                    get: { settings.data.pendingDuration },
                    set: { settings.data.pendingDuration = ($0 * 10).rounded() / 10 }), in: AppSettings.pendingDurations) {
                    Text("Hold to Start")
                }
                .labelsHidden()
                Text(verbatim: DelaySlider.text(settings.data.pendingDuration, digits: 1))
                    .monospacedDigit().frame(width: 48, alignment: .trailing)
            }
            caption("While the popup is open, you can also slide to volume, brightness, media or the timer. Hold there this long to start.")
            Toggle("Haptic Feedback", isOn: $settings.data.haptics)
            if MultitouchMonitor.shared.sensesPressure {
                Toggle("Press and hold an empty spot to see all actions", isOn: $settings.data.browsesOnEmptySpot)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var shortRestWarning: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(
                "This short, just touching a field can run something by accident. If you mostly press, turn off the Rest stage. The delay then counts from the first click.",
                systemImage: "exclamationmark.triangle.fill")
                .font(.callout).foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Turn Off Rest") { settings.data.setStage(0, isOn: false) }.cardButton(prominent: true)
                Button("Keep Anyway") { keepsShortRest = true }.cardButton()
            }
            .controlSize(.small)
        }
    }

    /// Gegen Gesten, die eine abgelegte Hand auslöst.
    @ViewBuilder
    private var restOptions: some View {
        row("Resting") {
            Picker("Resting", selection: Binding(
                get: { settings.data.restMode },
                set: { mode in
                    settings.data.restMode = mode
                    // Mit 0 Gramm änderte die Wahl nichts.
                    if mode == .startsWithWeight, settings.data.minimumPressure == 0 {
                        settings.data.minimumPressure = 40
                    }
                })) {
                Text("Starts Gestures").tag(RestMode.starts)
                if MultitouchMonitor.shared.sensesPressure {
                    Text("Only with Enough Weight").tag(RestMode.startsWithWeight)
                }
                Text("Does Nothing").tag(RestMode.ignored)
            }
            .labelsHidden()
        }
        switch settings.data.restMode {
        case .starts:
            EmptyView()
        case .startsWithWeight:
            PressureSlider(settings: settings, feed: model.feed)
            caption("Rest your hand as you do when typing. Set the slider higher than the bar goes.")
        case .ignored:
            caption("Gestures start with the first click, so resting hands do nothing.")
        }
    }

    private func caption(_ text: LocalizedStringKey) -> some View {
        Text(text).font(.callout).foregroundStyle(.subdued)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var appCard: some View {
        card("App", fillsHeight: false) {
            row("Transparency") {
                Slider(value: $settings.data.transparency, in: 0...GlassTransparency.maximum) {
                    Text("Transparency")
                }
                .labelsHidden()
                percent(settings.data.transparency)
            }
            row("Language") { LanguagePicker() }
            Toggle("Show in Dock", isOn: $settings.data.showsInDock)
            Toggle("Launch at Login", isOn: Binding(
                get: { model.launchesAtLogin }, set: { model.setLaunchesAtLogin($0) }))
            if let error = model.loginError {
                Text(error).font(.caption).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var updateCard: some View {
        card("Updates", fillsHeight: false) {
            HStack {
                Text("Version \(updater.version)")
                Spacer()
                Button("Check for Updates…") { updater.check() }.cardButton().disabled(!updater.canCheck)
            }
            if updater.isSupported {
                Toggle("Check for updates once a day", isOn: $updater.checksAutomatically)
                Toggle("Install updates automatically", isOn: $updater.installsAutomatically)
                    .disabled(!updater.checksAutomatically)
                caption("Asks GitHub for the latest version. Nothing about you is sent.")
            } else {
                caption("You built this version yourself. Only releases from GitHub update themselves.")
            }
        }
    }

    private var pressureCard: some View {
        let isGrams = settings.data.pressureMode == .grams
        return card("Click Stages") {
            Toggle("Several actions on one field", isOn: Binding(
                get: { settings.data.pressureMode != .off },
                set: { settings.data.pressureMode = $0 ? .clicks : .off }))
            Text("One for resting, one for the first and one for the second click of your trackpad.")
                .font(.callout).foregroundStyle(.subdued)
                .fixedSize(horizontal: false, vertical: true)
            if settings.data.pressureMode != .off { stageToggles }
            PressureTester(feed: model.feed, showsGrams: isGrams)
                .id(isGrams)
            Divider()
            Toggle("Experimental: measure pressure in grams", isOn: Binding(
                get: { isGrams }, set: { settings.data.pressureMode = $0 ? .grams : .clicks }))
            Label(
                "Gestures may start when you don't want them to. Use at your own risk.",
                systemImage: "exclamationmark.triangle.fill")
                .font(.callout).foregroundStyle(isGrams ? .orange : .subdued)
                .fixedSize(horizontal: false, vertical: true)
            if isGrams {
                PressureSlider(settings: settings, feed: model.feed)
                    .help("Rest your hand as you do when typing. Set the slider higher than the bar goes.")
            }
            Spacer(minLength: 0)
        }
    }

    /// Eine Stufe muss an bleiben.
    private var stageToggles: some View {
        HStack(spacing: 14) {
            ForEach(settings.data.pressureMode == .grams ? [1, 2] : [0, 1, 2], id: \.self) { stage in
                Toggle(PressureStages.title(stage), isOn: Binding(
                    get: { settings.data.enabledStages.contains(stage) },
                    set: { settings.data.setStage(stage, isOn: $0) }))
                    .disabled(settings.data.enabledStages == [stage])
            }
        }
        .fixedSize()
        .help("Actions on a stage that is off don't run. If a field has nothing else, it moves to the next stage.")
    }

    // MARK: - Bausteine

    private func card(
        _ title: LocalizedStringKey, fillsHeight: Bool = true, @ViewBuilder content: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.headline)
            content()
        }
        .toggleStyle(.checkbox)
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: fillsHeight ? .infinity : nil, alignment: .topLeading)
        .card()
    }

    private func percent(_ value: Double) -> some View {
        Text(verbatim: "\(Int((value * 100).rounded()))%")
            .monospacedDigit().frame(width: 48, alignment: .trailing)
    }

    private func row(_ title: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
        HStack(spacing: 10) {
            Text(title).frame(width: 96, alignment: .leading)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
