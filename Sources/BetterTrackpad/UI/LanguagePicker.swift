import SwiftUI

struct LanguagePicker: View {
    @State private var language = AppLanguage.current

    var body: some View {
        HStack(spacing: 10) {
            Picker("Language", selection: $language) {
                ForEach(AppLanguage.allCases) { Text(verbatim: $0.title).tag($0) }
            }
            .labelsHidden()
            .fixedSize()
            .onChange(of: language) { language.select() }
            if language != AppLanguage.atLaunch {
                Button("Restart to Apply") { AppLanguage.relaunch() }
            }
        }
    }
}
