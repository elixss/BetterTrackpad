import SwiftUI

/// Auswahl der Tasten, die für eine Geste gehalten werden.
struct ModifierPicker: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        HStack(spacing: 6) {
            ForEach(ModifierKey.allCases) { key in
                let isOn = settings.data.modifiers.contains(key)
                Button { settings.toggle(key) } label: {
                    Image(systemName: key.symbol)
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 34, height: 26)
                        .background(
                            isOn ? Color.accentColor : .white.opacity(0.08),
                            in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(key.title)
                .accessibilityLabel(key.title)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }
}
