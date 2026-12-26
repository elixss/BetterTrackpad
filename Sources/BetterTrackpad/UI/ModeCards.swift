import GestureCore
import SwiftUI

/// Womit eine Geste beginnt: zwei Karten zur Wahl.
struct ModeCards: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        GlassGroup(spacing: 8) {
            HStack(spacing: 14) {
                card(
                    .key, "keyboard", "Hold Key",
                    "Hold a key and touch a field. Nothing happens by accident.")
                card(
                    .rest, "hand.tap.fill", "Rest Finger",
                    "Rest a finger on a field until it clicks. No key needed.")
            }
        }
    }

    private func card(
        _ activation: Activation, _ symbol: String, _ title: LocalizedStringKey,
        _ text: LocalizedStringKey
    ) -> some View {
        let isOn = settings.data.activation == activation
        return Button {
            withAnimation(.spring(duration: 0.25)) { settings.data.activation = activation }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: symbol).font(.system(size: 22, weight: .semibold))
                    Spacer()
                    Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(.white.opacity(isOn ? 1 : 0.4))
                }
                .frame(height: 28)
                Text(title).font(.headline)
                Text(text).font(.callout).foregroundStyle(.subdued)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 130, maxHeight: 130, alignment: .topLeading)
            .glassControl(
                RoundedRectangle(cornerRadius: 24, style: .continuous),
                tint: isOn ? .accentColor : .white.opacity(0.4), isSelected: isOn)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
