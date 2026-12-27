import SwiftUI

/// Oben im Hauptfenster, solange das Recht fehlt und das Preset es braucht.
struct AccessCard: View {
    var showInfo: () -> Void
    var allow: () -> Void
    var dismiss: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "hand.raised.fill").font(.title2).foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("Allow “\(AccessPermission.name)”").font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Optional. Some actions in this preset press keys or move windows.")
                    .font(.callout).foregroundStyle(.subdued)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button(action: showInfo) { Label("What for?", systemImage: "info.circle") }
                .cardButton().fixedSize()
            Button("Not Now", action: dismiss).cardButton().fixedSize()
            Button("Allow…", action: allow).cardButton(prominent: true).fixedSize()
        }
        .padding(14)
        .card(cornerRadius: 20)
    }
}

/// Zeigt vereinfacht, wofür die App das Recht nutzt und wofür nicht.
struct AccessInfo: View {
    static let width: CGFloat = 600

    var isGranted: Bool
    var allow: () -> Void
    var close: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 4) {
                Text("What Better Trackpad Does With It").font(.title2.bold())
                Text(verbatim: AccessPermission.name).font(.callout).foregroundStyle(.subdued)
            }
            .multilineTextAlignment(.center)
            flow
            HStack(alignment: .top, spacing: 12) {
                uses
                nevers
            }
            .fixedSize(horizontal: false, vertical: true)
            sourceCode
            if !isGranted, AccessPermission.isAddedByHand { warning }
            HStack {
                Text("Optional. Everything else works without it.")
                    .font(.callout).foregroundStyle(.subdued)
                Spacer()
                Button("Close", action: close).cardButton().keyboardShortcut(.cancelAction)
                if !isGranted {
                    Button("Allow…", action: allow).cardButton(prominent: true)
                }
            }
            .controlSize(.large)
        }
        .padding(24)
        .frame(width: Self.width)
        .fixedSize(horizontal: false, vertical: true)
        .background(WindowBackdrop())
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
    }

    // MARK: - Der Weg einer Geste

    private var flow: some View {
        VStack(spacing: 12) {
            HStack(spacing: 0) {
                station("hand.point.up.left.fill", .teal, "Your gesture")
                arrow
                station("rectangle.and.hand.point.up.left.filled", .accentColor, "Better Trackpad")
                arrow
                station("macwindow", .orange, "Your apps")
            }
            Label("All data stays on your Mac", systemImage: "lock.fill")
                .font(.callout.bold())
                .padding(.horizontal, 12).padding(.vertical, 5)
                .background(.green.opacity(0.3), in: Capsule())
        }
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(.green.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
        }
        .accessibilityElement(children: .combine)
    }

    private func station(_ symbol: String, _ tint: Color, _ title: LocalizedStringKey) -> some View {
        VStack(spacing: 8) {
            GlassBadge(symbol: symbol, tint: tint, size: 50)
            Text(title).font(.callout.weight(.medium))
        }
        .frame(width: 130)
    }

    private var arrow: some View {
        Image(systemName: "arrow.right").font(.title3.bold()).foregroundStyle(.subdued)
            .padding(.bottom, 24)
            .accessibilityHidden(true)
    }

    // MARK: - Was die App tut und was nicht

    private var uses: some View {
        list("Only this", "checkmark.circle.fill", .green) {
            item("cursorarrow", "Hold the pointer still during a gesture")
            item("command", "Press keys for you, such as ⌘C")
            item("rectangle.split.2x1", "Arrange windows")
            item("bell", "Open Notification Center")
        }
    }

    private var nevers: some View {
        list("Never this", "xmark.circle.fill", .red) {
            item("keyboard", "Read what you type")
            item("photo.on.rectangle", "Look at photos, messages or mail")
            item("eye", "Record your screen")
            item("network", "Send your data anywhere")
        }
    }

    private func list(
        _ title: LocalizedStringKey, _ symbol: String, _ tint: Color, @ViewBuilder content: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label { Text(title) } icon: { Image(systemName: symbol).foregroundStyle(tint) }
                .font(.headline)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card(cornerRadius: 20)
    }

    private func item(_ symbol: String, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol).foregroundStyle(.subdued).frame(width: 20)
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var sourceCode: some View {
        HStack(spacing: 12) {
            Image(systemName: "chevron.left.forwardslash.chevron.right").font(.title3).foregroundStyle(.green)
            Text("The source code is open, so anyone can check this. The app only goes online to look for updates.")
                .font(.callout).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Link(destination: AccessPermission.sourceCode) {
                Label("Source Code", systemImage: "arrow.up.right")
            }
            .cardButton().fixedSize()
        }
        .padding(14)
        .card(cornerRadius: 20)
    }

    private var warning: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: "exclamationmark.octagon.fill").foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 4) {
                Text("macOS shows five red warnings. They list what any app could do with this permission, not what Better Trackpad does.")
                Text("Click +, choose Better Trackpad, then “Override System Protections”.")
                    .foregroundStyle(.subdued)
            }
            .font(.callout)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .card(cornerRadius: 20)
    }
}

private struct ShowAccessInfoKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}

extension EnvironmentValues {
    /// Öffnet die Erklärung. `nil`, wenn das Recht schon erteilt ist.
    var showAccessInfo: (() -> Void)? {
        get { self[ShowAccessInfoKey.self] }
        set { self[ShowAccessInfoKey.self] = newValue }
    }
}
