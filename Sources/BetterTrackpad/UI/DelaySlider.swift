import SwiftUI

/// Wie lange man eine Stufe halten muss, bis sie gilt.
struct DelaySlider: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        HStack(spacing: 10) {
            Slider(value: Binding(
                get: { settings.data.delay },
                set: { settings.data.delay = ($0 * 20).rounded() / 20 }), in: AppSettings.delays) {
                Text("Delay")
            }
            .labelsHidden()
            .accessibilityValue(Text(verbatim: text))
            Text(verbatim: text).monospacedDigit().frame(width: 48, alignment: .trailing)
        }
        .help("How long you hold a click stage before it counts. This also applies when you press harder or ease off.")
    }

    private var text: String { Self.text(settings.data.delay, digits: 2) }

    static func text(_ seconds: Double, digits: Int) -> String {
        seconds < 0.5 * pow(10, -Double(digits))
            ? String(localized: "None") : seconds.formatted(.number.precision(.fractionLength(digits))) + " s"
    }
}
