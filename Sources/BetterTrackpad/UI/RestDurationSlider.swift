import SwiftUI

/// Wie lange der Finger im Modus „Finger auflegen“ still liegen muss.
struct RestDurationSlider: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        HStack(spacing: 10) {
            Slider(value: $settings.data.restDuration, in: AppSettings.restDurations) {
                Text("Rest Duration")
            }
            .labelsHidden()
            .accessibilityValue(Text(verbatim: text))
            Text(verbatim: text).monospacedDigit().frame(width: 48, alignment: .trailing)
        }
        .help("A longer duration prevents accidental gestures.")
    }

    private var text: String {
        settings.data.restDuration.formatted(.number.precision(.fractionLength(1))) + " s"
    }
}
