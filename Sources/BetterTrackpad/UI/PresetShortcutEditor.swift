import SwiftUI

/// Legt das Tastenkürzel fest, das ein Preset aus jeder App heraus aktiviert.
struct PresetShortcutEditor: View {
    @ObservedObject var settings: AppSettings
    var preset: GridPreset
    @State private var problem: LocalizedStringKey?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Shortcut for “\(preset.name)”").font(.headline)
            Text("Switches to this preset from any app.").font(.callout).foregroundStyle(.secondary)
            HStack {
                ShortcutRecorder(shortcut: Binding(
                    get: { settings.data.presetShortcuts[preset.id] }, set: set))
                if settings.data.presetShortcuts[preset.id] != nil {
                    Button("Remove") { set(nil) }.controlSize(.small)
                }
            }
            if let problem {
                Text(problem).font(.callout).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(width: 270)
    }

    private func set(_ shortcut: KeyShortcut?) {
        problem = nil
        if let shortcut {
            guard GlobalHotKeys.isAllowed(shortcut) else {
                problem = "Use at least ⌘, ⌥ or ⌃."
                return
            }
            guard GlobalHotKeys.isFree(shortcut) else {
                problem = "Another app already uses this shortcut."
                return
            }
        }
        settings.data.setShortcut(shortcut, for: preset.id)
    }
}
