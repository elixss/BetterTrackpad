import GestureCore
import SwiftUI

/// Rechte Spalte: ein Preset wählen oder das markierte Feld bearbeiten.
struct Inspector: View {
    @ObservedObject var settings: AppSettings
    @Binding var selection: UUID?
    /// Welche Druckstufe des Felds bearbeitet wird, 0 ist die einfache Aktion.
    @Binding var stage: Int
    /// Im Tutorial geht es nur um das Feld und ums Sichern.
    var isPractice = false
    var test: (MacroAction) -> Void

    @State private var tab = Tab.builtIn
    @State private var naming: Naming?
    @State private var name = ""
    @State private var deleted: GridPreset?

    private enum Tab { case builtIn, personal, field }

    /// Wofür gerade ein Name eingegeben wird.
    private enum Naming {
        case copy, empty
        case rename(String)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !isPractice {
                Picker("View", selection: $tab) {
                    Text("Built-In").tag(Tab.builtIn)
                    Text("My Presets").tag(Tab.personal)
                    Text("Field").tag(Tab.field)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            switch tab {
            case .builtIn, .personal:
                PresetGallery(
                    settings: settings, builtIn: tab == .builtIn, isEditable: true,
                    rename: { ask(.rename($0.id), suggestion: $0.name) },
                    delete: { deleted = $0 })
            case .field:
                if let index = settings.data.grid.fields.firstIndex(where: { $0.id == selection }) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            FieldEditor(
                                settings: settings, field: binding(settings.data.grid.fields[index]),
                                stage: $stage, duplicate: duplicateField, delete: deleteField, test: test)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollIndicators(.never)
                } else {
                    overview
                    Spacer(minLength: 0)
                }
            }

            if settings.data.isEdited { saveBar }
            footer
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card()
        .onChange(of: selection) { _, field in
            if field != nil { tab = .field }
        }
        .onChange(of: settings.data.preset.id, initial: true) { old, _ in
            if isPractice { return tab = .field }
            // Beim ersten Bearbeiten entsteht eine Kopie. Auswahl und Klickstufe
            // bleiben erhalten, auch wenn gerade ein Feld gezogen wird.
            if tab == .field, GridPreset.builtIn.contains(where: { $0.id == old }),
               !settings.data.preset.isBuiltIn, settings.data.grid.fields.contains(where: { $0.id == selection }) {
                return
            }
            selection = nil
            tab = settings.data.preset.isBuiltIn ? .builtIn : .personal
        }
        .onChange(of: settings.data.grid.fields.map(\.id)) { _, ids in
            if let selection, !ids.contains(selection) { self.selection = nil }
        }
        .alert(
            namingTitle, isPresented: Binding(get: { naming != nil }, set: { if !$0 { naming = nil } })
        ) {
            TextField("Name", text: $name)
            Button("Save", action: finishNaming)
            Button("Cancel", role: .cancel) {}
        }
        .alert(
            "Delete “\(deleted?.name ?? "")”?",
            isPresented: Binding(get: { deleted != nil }, set: { if !$0 { deleted = nil } })
        ) {
            Button("Delete", role: .destructive) {
                if let deleted { settings.data.deletePreset(deleted.id) }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    // MARK: - Presets

    private var saveBar: some View {
        VStack(spacing: 8) {
            HStack {
                Label("Unsaved changes", systemImage: "circle.fill")
                    .labelStyle(DotLabelStyle())
                    .font(.callout)
                Spacer()
                Button("Revert") {
                    withAnimation(.spring(duration: 0.25)) { settings.data.revertPreset() }
                }
                .cardButton()
                .controlSize(.small)
            }
            HStack(spacing: 8) {
                Button { settings.data.savePreset() } label: {
                    Text("Save").frame(maxWidth: .infinity)
                }
                .cardButton(prominent: true)
                .tutorialMark(.save, cornerRadius: 12)
                if !isPractice {
                    Button {
                        ask(.copy, suggestion: settings.data.freeName(settings.data.preset.name))
                    } label: {
                        Text("Save as New…").frame(maxWidth: .infinity)
                    }
                    .cardButton()
                }
            }
        }
        .padding(10)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    @ViewBuilder
    private var footer: some View {
        switch tab {
        case .builtIn, .personal:
            HStack(spacing: 8) {
                Button {
                    ask(.empty, suggestion: settings.data.freeName(String(localized: "My Preset")))
                } label: {
                    Label("New Preset…", systemImage: "plus").frame(maxWidth: .infinity)
                }
                Button { PresetSharing.chooseAndImport(into: settings) } label: {
                    Label("Import…", systemImage: "square.and.arrow.down").frame(maxWidth: .infinity)
                }
            }
            .cardButton()
        case .field:
            Button(action: addField) {
                Label("Add Field", systemImage: "plus").frame(maxWidth: .infinity)
            }
            .cardButton()
            .disabled(settings.data.grid.firstFreeCell == nil)
        }
    }

    private var namingTitle: LocalizedStringKey {
        if case .rename? = naming { return "Rename Preset" }
        return "Name of the New Preset"
    }

    private func ask(_ purpose: Naming, suggestion: String) {
        name = suggestion
        naming = purpose
    }

    private func finishNaming() {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let naming, !name.isEmpty else { return }
        switch naming {
        case .copy:
            settings.data.savePreset(as: name)
        case .empty:
            settings.data.addEmptyPreset(named: name)
        case .rename(let id):
            settings.data.renamePreset(id, to: name)
        }
    }

    // MARK: - Feld

    /// Über die ID statt den Index: Beim Löschen zeichnet SwiftUI das Feld noch einmal.
    private func binding(_ field: GridField) -> Binding<GridField> {
        Binding(
            get: { settings.data.grid.fields.first { $0.id == field.id } ?? field },
            set: { changed in
                guard let index = settings.data.grid.fields.firstIndex(where: { $0.id == field.id })
                else { return }
                settings.data.grid.fields[index] = changed
            })
    }

    private var overview: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Drag across empty cells to create a field. Drag a field to move it, or its corner to resize it.")
            Text("Every field can run any function: apps, keyboard shortcuts, Siri Shortcuts and more. Empty cells stay normal trackpad.")
        }
        .font(.callout)
        .foregroundStyle(.subdued)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func addField() {
        guard let cell = settings.data.grid.firstFreeCell else { return }
        selection = settings.addField(GridArea(column: cell.column, row: cell.row))
    }

    private func duplicateField() {
        guard let selection else { return }
        withAnimation(.spring(duration: 0.25)) {
            self.selection = settings.duplicateField(selection) ?? selection
        }
    }

    private func deleteField() {
        if let selection { settings.removeField(selection) }
        selection = nil
    }
}

private struct DotLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.font(.system(size: 6)).foregroundStyle(.orange)
            configuration.title
        }
    }
}

private struct FieldEditor: View {
    @ObservedObject var settings: AppSettings
    @Binding var field: GridField
    @Binding var stage: Int
    var duplicate: () -> Void
    var delete: () -> Void
    var test: (MacroAction) -> Void

    var body: some View {
        if settings.pressureMode != .off, shown > 0 {
            levelEditor(field.activeLevels[shown - 1])
        } else {
            fieldEditor
        }
    }

    /// Auf der gewählten Stufe liegt vielleicht nichts mehr.
    private var shown: Int { field.usedStages.contains(stage) ? stage : field.usedStages.first ?? 0 }

    /// Leert die Stufe. Die letzte Aktion bleibt, sonst täte das Feld nichts mehr.
    @ViewBuilder
    private var deleteAction: some View {
        if field.usedStages.count > 1 {
            Button(role: .destructive) {
                withAnimation(.spring(duration: 0.25)) {
                    field.setAction(nil, at: shown, grams: settings.data.minimumPressure)
                    stage = field.usedStages.first ?? 0
                }
            } label: {
                Label("Delete Action", systemImage: "trash")
            }
            .cardButton()
        }
    }

    private var functionPicker: some View {
        HStack {
            Text("Function").font(.headline)
            Spacer()
            Picker("Function", selection: Binding(
                get: { field.function },
                set: { new in
                    withAnimation(.spring(duration: 0.25)) {
                        field.change(to: new, grams: settings.data.minimumPressure)
                        stage = field.occupiedStages.first ?? 0
                    }
                })) {
                ForEach(GridField.Function.allCases) { function in
                    Label(function.title, systemImage: function.symbol).tag(function)
                }
            }
            .labelsHidden()
            .fixedSize()
        }
    }

    @ViewBuilder
    private var fieldButtons: some View {
        let isFull = settings.data.grid.firstFreeCell == nil
        HStack(spacing: 8) {
            Button(action: duplicate) {
                Label("Duplicate", systemImage: "plus.square.on.square")
            }
            .cardButton()
            .disabled(isFull)
            .help(isFull ? Text("No free cell left for a copy.") : Text(verbatim: "⌘D"))
            Button(role: .destructive, action: delete) {
                Label("Delete Field", systemImage: "trash")
            }
            .cardButton()
        }
        .lineLimit(1)
    }

    /// Eine weitere Aktion bei festerem Druck.
    @ViewBuilder
    private func levelEditor(_ level: PressureLevel) -> some View {
        // Sonst steht das bei der Aktion fürs Auflegen.
        let isFirst = shown == field.usedStages.first
        if isFirst { functionPicker }
        Text(PressureStages.title(shown)).font(.headline)
        Text("Runs at this click stage. Press harder or lighter to switch, then lift.")
            .font(.callout)
            .foregroundStyle(.subdued)
            .fixedSize(horizontal: false, vertical: true)
        // Über die ID statt den Index: Beim Löschen zeichnet SwiftUI die Stufe noch einmal.
        MacroRow(
            macro: Binding(
                get: { field.levels.first { $0.id == level.id }?.action ?? level.action },
                set: { action in
                    guard let index = field.levels.firstIndex(where: { $0.id == level.id }) else { return }
                    field.levels[index].action = action
                }),
            presets: settings.data.allPresets, test: { test(level.action) })
            .id(level.id)
        holdOptions
        deleteAction
        if isFirst { fieldButtons }
    }

    @ViewBuilder
    private var fieldEditor: some View {
        functionPicker
        Text(explanation)
            .font(.callout)
            .foregroundStyle(.subdued)
            .fixedSize(horizontal: false, vertical: true)
        if field.function == .action {
            // Ohne Stufen gilt die erste Aktion, auch wenn sie auf einem Klick liegt.
            MacroRow(
                macro: Binding(
                    get: { field.mainAction },
                    set: { field.setAction($0, at: field.usedStages.first ?? 0, grams: settings.data.minimumPressure) }),
                presets: settings.data.allPresets, test: { test(field.mainAction) })
                .tutorialMark(.action, cornerRadius: 14, outset: 0)
                .id(field.id)
            if !field.opensChooser { holdOptions }
        } else if field.function.slider != nil {
            Picker("Direction", selection: $field.isHorizontal) {
                Text("Up and Down").tag(false)
                Text("Left and Right").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
        if field.function != .action { instantOption }
        if field.function == .media { mediaOptions }
        if settings.pressureMode != .off { deleteAction }
        fieldButtons
    }

    /// Bei mehreren Aktionen gilt es für die festeste, sonst käme man nie bis dorthin.
    @ViewBuilder
    private var instantOption: some View {
        let isAction = field.function == .action
        if !isAction || settings.pressureMode == .off || shown == field.usedStages.last {
            VStack(alignment: .leading, spacing: 8) {
                Toggle(isAction ? "Run instantly" : "Start instantly", isOn: $field.isInstant)
                    .toggleStyle(.checkbox)
                if field.isInstant {
                    let isTouch = (field.occupiedStages.first ?? 0) == 0 && !settings.data.startsWithClick
                    Text(settings.data.activation == .rest && isTouch
                        ? "Reacts the moment a finger lands here, even if you only want to move the pointer."
                        : "Reacts the moment you touch or press, without a delay and without lifting.")
                        .font(.caption)
                        .foregroundStyle(settings.data.activation == .rest && isTouch ? .orange : .subdued)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    @ViewBuilder
    private var holdOptions: some View {
        instantOption
        // Sofort heißt: Es gibt kein Halten mehr.
        if !field.isInstant || field.usedStages.count > 1 { holdOption }
    }

    private var holdOption: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Also run without lifting", isOn: Binding(
                get: { field.holdDuration > 0 }, set: { isOn in
                    let standard = settings.data.fieldDefaults.holdDuration
                    field.holdDuration = isOn ? standard > 0 ? standard : 3 : 0
                }))
                .toggleStyle(.checkbox)
            if field.holdDuration > 0 {
                HStack(spacing: 10) {
                    Slider(
                        value: Binding(
                            get: { field.holdDuration },
                            set: { field.holdDuration = ($0 * 2).rounded() / 2 }),
                        in: GridField.holdDurations
                    ) { Text("Hold Duration") }
                        .labelsHidden()
                        .accessibilityValue(Text(verbatim: holdText))
                    Text(verbatim: holdText).monospacedDigit().frame(width: 48, alignment: .trailing)
                }
                if settings.data.activation == .rest {
                    Text("Only after a click or after sliding here, so that a resting hand doesn't run anything.")
                        .font(.caption)
                        .foregroundStyle(.subdued)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var holdText: String {
        field.holdDuration.formatted(.number.precision(.fractionLength(1))) + " s"
    }

    private var explanation: String {
        let isKey = settings.data.activation == .key
        if field.function != .action, field.stage > 0, settings.pressureMode != .off {
            if field.function == .timer {
                return String(localized: "Press the field, then slide up for hours and right for minutes. You can ease off after pressing.")
            }
            return isKey
                ? String(localized: "Hold the key and press the field, then slide. You can ease off after pressing; it ends when you lift.")
                : String(localized: "Press the field, then slide. You can ease off after pressing; it ends when you lift.")
        }
        switch field.function {
        case .action where field.opensChooser:
            return isKey
                ? String(localized: "Hold the key, touch the field, slide to a preset and lift. If you lift without sliding, the list stays open.")
                : String(localized: "Rest a finger on the field until it clicks, slide to a preset and lift. If you lift without sliding, the list stays open.")
        case .action:
            return isKey
                ? String(localized: "Hold the key, touch the field and lift to run the action. Slide to an empty cell to cancel.")
                : String(localized: "Rest a finger on the field until it clicks, then lift to run the action. Slide to an empty cell to cancel.")
        case .timer:
            return String(localized: "Rest a finger until it clicks, then slide up for hours and right for minutes.")
                + "\n\n" + String(localized: "Slide back to zero or add a second finger to cancel. A running timer is shown in the menu bar, where you can also cancel it.")
        case .volume, .brightness, .media:
            return isKey
                ? String(localized: "Hold the key and slide, starting on this field.")
                : String(localized: "Rest a finger on the field until it clicks, then slide.")
        }
    }

    private var mediaOptions: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker(String(localized: "media.skip", defaultValue: "Skip"), selection: $settings.data.mediaMode) {
                Text("Automatic").tag(MediaMode.automatic)
                Text("Arrow Keys").tag(MediaMode.arrowKeys)
            }
            .pickerStyle(.segmented)
            Text(settings.data.mediaMode == .automatic
                ? "Jumps to the chosen position in whatever is playing. If an app doesn't support that, arrow keys are sent instead."
                : "Always sends arrow keys to the active app. Useful for video sites that can't be skipped otherwise.")
                .font(.caption)
                .foregroundStyle(.subdued)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
