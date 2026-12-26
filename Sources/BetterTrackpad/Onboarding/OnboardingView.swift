import GestureCore
import SwiftUI

struct OnboardingView: View {
    static let size = NSSize(width: 780, height: 580)

    @ObservedObject var settings: AppSettings
    @ObservedObject var model: OnboardingModel
    @ObservedObject var system: SettingsModel
    var finish: () -> Void
    var openEditor: () -> Void
    var learnEditor: () -> Void
    @State private var showsBuiltIn = true

    var body: some View {
        VStack(spacing: 20) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .id(model.step)
                .transition(.opacity)
            footer
        }
        .padding(.horizontal, 32)
        .padding(.top, 20)
        .padding(.bottom, 24)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(WindowBackdrop().ignoresSafeArea())
        // Fest, denn Glas schaltet die Standardfarbe vor hellem Hintergrund auf Schwarz.
        .foregroundStyle(.white)
        .environment(\.glassTransparency, settings.data.transparency)
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var content: some View {
        switch model.step {
        case .welcome: welcome
        case .access: access
        case .login: login
        case .agents: agents
        case .preset: preset
        case .mode: mode
        case .apps: apps
        case .tutorial: TutorialView(settings: settings, model: model, system: system)
        case .done: done
        }
    }

    // MARK: - Schritte

    private var welcome: some View {
        page(
            "rectangle.and.hand.point.up.left.filled", .accentColor, "Welcome to Better Trackpad",
            "Your trackpad becomes a hub for shortcuts and actions that you can customize down to the last detail.",
            isBeta: true
        ) {
            pointList {
                point(SliderFunction.volume.symbol, SliderFunction.volume.tint, "Slide on a field to change volume or brightness, or to skip through media.")
                point(GridField.Function.action.symbol, GridField.Function.action.tint, "Pick your own functions, such as apps, screenshots and shortcuts.")
                point(MacroKind.switchPreset.symbol, GridField.Function.timer.tint, "Switch between presets for media, windows, writing and more.")
            }
            HStack(spacing: 10) {
                Text("Language").foregroundStyle(.subdued)
                LanguagePicker()
            }
            .fixedSize()
        }
    }

    private var access: some View {
        page(
            "hand.raised.fill", .orange, "Allow Accessibility Access",
            "This is the only permission Better Trackpad needs."
        ) {
            pointList {
                point("cursorarrow", .white, "Holds the pointer still while you use a gesture.")
                point("keyboard", .white, "Sends keyboard shortcuts for your functions.")
                point("lock.fill", .white, "What you type isn't recorded or sent. The app only goes online to look for updates.")
            }
            HStack(spacing: 12) {
                if system.isTrusted {
                    Label("Access allowed", systemImage: "checkmark.circle.fill")
                        .font(.headline).foregroundStyle(.green)
                } else {
                    Text("Turn on Better Trackpad in the list.").foregroundStyle(.subdued)
                    Spacer()
                    Button("System Settings") { system.openAccessibilitySettings() }.cardButton()
                    Button("Allow…") { system.requestAccess() }.cardButton(prominent: true)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 30)
            .padding(14)
            .card(cornerRadius: 22)
        }
    }

    private var login: some View {
        page(
            "power", .green, "Start Automatically",
            "Better Trackpad only works while it's running. It waits quietly in the menu bar."
        ) {
            VStack(spacing: 10) {
                Toggle(isOn: Binding(
                    get: { system.launchesAtLogin }, set: { system.setLaunchesAtLogin($0) })
                ) {
                    Text("Launch at Login").font(.headline)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .toggleStyle(.switch)
                .controlSize(.large)
                if let error = system.loginError, !system.launchesAtLogin {
                    Text(error).font(.callout).foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(16)
            .card(cornerRadius: 22)
            Text("You can change this at any time in Settings.")
                .font(.callout).foregroundStyle(.subdued)
        }
    }

    private var agents: some View {
        VStack(spacing: 18) {
            VStack(spacing: 8) {
                Text("Let an Agent Set It Up").font(.largeTitle.bold())
                Text("Optional. You can do everything yourself, too.")
                    .font(.title3).foregroundStyle(.subdued)
            }
            AgentOptions(settings: settings)
        }
        .frame(maxWidth: 620)
    }

    private var preset: some View {
        VStack(spacing: 18) {
            VStack(spacing: 8) {
                Text("Choose a Preset").font(.largeTitle.bold())
                Text("It decides where things are on your trackpad. You can switch and edit it at any time.")
                    .font(.title3).foregroundStyle(.subdued)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 12) {
                if !settings.data.presets.isEmpty {
                    Picker("Presets", selection: $showsBuiltIn) {
                        Text("Built-In").tag(true)
                        Text("My Presets").tag(false)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
                PresetGallery(settings: settings, builtIn: showsBuiltIn || settings.data.presets.isEmpty, columns: 4)
            }
            .onChange(of: settings.data.preset.id, initial: true) { showsBuiltIn = settings.data.preset.isBuiltIn }
            .padding(16)
            .card()
        }
        .frame(maxWidth: 620)
    }

    private var mode: some View {
        page(
            "hand.point.up.left.fill", .accentColor, "How Should Gestures Start?",
            "The tutorial shows you the mode you choose here."
        ) {
            ModeCards(settings: settings)
            HStack(spacing: 12) {
                if settings.data.activation == .key {
                    Text("Key to hold")
                    ModifierPicker(settings: settings)
                } else {
                    Text("Rest Duration")
                    RestDurationSlider(settings: settings).frame(width: 300)
                }
            }
            .frame(height: 28)
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .card(cornerRadius: 22)
        }
    }

    private var apps: some View {
        page(
            "app.badge.checkmark.fill", .purple, "Apps Without Gestures",
            "Choose apps where nothing should happen, such as games or drawing apps."
        ) {
            ExcludedApps(settings: settings)
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card(cornerRadius: 22)
            Label("The tutorial is optional, but we recommend it. It takes about a minute.", systemImage: "graduationcap.fill")
                .font(.callout)
        }
    }

    private var done: some View {
        page(
            "checkmark.circle.fill", .green, "You're All Set",
            "Click the icon in the menu bar to change presets, fields and the mode."
        ) {
            Label("Right-click the icon to repeat the tutorial at any time.",
                  systemImage: "rectangle.and.hand.point.up.left.filled")
                .foregroundStyle(.subdued)
            HStack(spacing: 12) {
                Button("Learn the Gestures") { model.go(to: .mode) }.glassButton()
                Button("Edit Fields", action: openEditor).glassButton()
                Button("Learn the Editor", action: learnEditor).glassButton()
            }
            .controlSize(.large)
        }
    }

    // MARK: - Bausteine

    private func page(
        _ symbol: String, _ tint: Color, _ title: LocalizedStringKey, _ text: LocalizedStringKey,
        isBeta: Bool = false, @ViewBuilder content: () -> some View
    ) -> some View {
        VStack(spacing: 20) {
            GlassBadge(symbol: symbol, tint: tint, size: 76)
            VStack(spacing: 8) {
                Text(title).font(.largeTitle.bold())
                if isBeta { MaturityBadge(text: "Beta", tint: .orange) }
                Text(text).font(.title3).foregroundStyle(.subdued)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            content()
        }
        .frame(maxWidth: 560)
    }

    private func pointList(@ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 14, content: content)
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(cornerRadius: 22)
    }

    private func point(_ symbol: String, _ tint: Color, _ text: LocalizedStringKey) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold))
                .foregroundStyle(tint).frame(width: 28)
            Text(text).font(.body).fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Fußzeile

    private var footer: some View {
        ZStack {
            HStack(spacing: 7) {
                ForEach(model.steps, id: \.self) { step in
                    Circle()
                        .fill(.white.opacity(step == model.step ? 0.95 : 0.3))
                        .frame(width: 7, height: 7)
                }
            }
            .accessibilityHidden(true)
            HStack {
                if !model.isFirstStep {
                    Button("Back") { model.back() }.glassButton()
                }
                Spacer()
                if model.step == .apps || model.step == .tutorial {
                    Button("Skip Tutorial") { model.go(to: .done) }.glassButton()
                }
                Button(nextTitle) { model.step == .done ? finish() : model.next() }
                    .glassButton(prominent: isNextProminent)
                    .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
        }
    }

    private var isNextProminent: Bool {
        switch model.step {
        case .access: return system.isTrusted
        default: return true
        }
    }

    private var nextTitle: LocalizedStringKey {
        switch model.step {
        case .welcome: return "Get Started"
        case .access: return system.isTrusted ? "Continue" : "Not Now"
        case .login, .agents, .preset, .mode: return "Continue"
        case .apps: return "Start Tutorial"
        case .tutorial: return "Next"
        case .done: return "Done"
        }
    }
}
