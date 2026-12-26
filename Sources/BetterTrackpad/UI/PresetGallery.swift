import SwiftUI

/// Ein Reiter zeigt die Vorlagen nach Rastergröße, der andere die eigenen Presets.
struct PresetGallery: View {
    @ObservedObject var settings: AppSettings
    var builtIn: Bool
    var columns = 2
    /// In der Einführung fehlt das Menü, dort geht es nur ums Auswählen.
    var isEditable = false
    /// Nur bei eigenen Presets.
    var rename: ((GridPreset) -> Void)?
    var delete: ((GridPreset) -> Void)?
    /// Das Preset, dessen Kürzel gerade festgelegt wird.
    @State private var shortcutID: String?
    /// Der Scrollbalken liegt im Rand der Karte, sonst verdeckte er Menüs und Maße.
    private var gutter: CGFloat { isEditable ? 16 : 0 }

    var body: some View {
        if !builtIn && settings.data.presets.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "square.stack.3d.up").font(.largeTitle).foregroundStyle(.subdued)
                Text("No Presets Yet").font(.headline)
                Text("Edit a built-in preset to add a copy here. You can also create or import a preset.")
                    .foregroundStyle(.subdued).font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { reader in
                ScrollView {
                    Group {
                        if builtIn {
                            VStack(spacing: 14) {
                                ForEach(GridPreset.groups) { group in
                                    VStack(spacing: 8) {
                                        heading(group)
                                        cards(group.presets)
                                    }
                                }
                            }
                        } else {
                            cards(settings.data.presets)
                        }
                    }
                    .padding(1)
                    .padding(.trailing, gutter)
                }
                .padding(.trailing, -gutter)
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicatorsFlash(onAppear: true)
                .onChange(of: settings.data.preset.id, initial: true) { _, id in
                    if isEditable, settings.data.preset.isBuiltIn == builtIn { reader.scrollTo(id) }
                }
            }
            .id(builtIn)
        }
    }

    private func heading(_ group: GridPreset.Group) -> some View {
        HStack(spacing: 10) {
            Text(group.id.title).font(.headline)
            Rectangle().fill(.white.opacity(0.15)).frame(height: 1)
            if group.id != .other, let first = group.presets.first {
                Text(first.layout.dimensions).font(.callout.monospacedDigit()).foregroundStyle(.subdued)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func cards(_ presets: [GridPreset]) -> some View {
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columns),
            spacing: isEditable ? 10 : 12
        ) {
            ForEach(presets) { preset in card(preset) }
        }
    }

    private func card(_ preset: GridPreset) -> some View {
        let isSelected = preset.id == settings.data.preset.id
        let isEdited = settings.data.drafts[preset.id] != nil
        let layout = settings.data.layout(of: preset)
        return Button {
            withAnimation(.spring(duration: 0.25)) { settings.data.presetID = preset.id }
        } label: {
            VStack(spacing: 5) {
                GridThumbnail(layout: layout)
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(
                                isSelected ? Color.accentColor : .white.opacity(0.12),
                                lineWidth: isSelected ? 2.5 : 1)
                    }
                    .frame(height: isEditable && builtIn ? 63 : 76)
                HStack(spacing: 4) {
                    Text(preset.name).lineLimit(1).minimumScaleFactor(0.85)
                    if let shortcut = settings.data.presetShortcuts[preset.id] {
                        Text(verbatim: shortcut.localizedLabel).font(.caption).foregroundStyle(.subdued)
                            .fixedSize()
                    }
                    if isEdited {
                        Circle().fill(.orange).frame(width: 6, height: 6)
                            .help("Unsaved changes")
                    }
                }
                .font(.callout.weight(isSelected ? .semibold : .regular))
                .frame(maxWidth: .infinity)
                .padding(.horizontal, isEditable ? 16 : 0)
                if !builtIn || PresetSize(layout) == .other {
                    Text(layout.dimensions).font(.caption.monospacedDigit()).foregroundStyle(.subdued)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: "\(preset.name), \(layout.dimensions)"))
        .accessibilityValue(isEdited ? Text("Unsaved changes") : Text(verbatim: ""))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .overlay(alignment: .bottomTrailing) {
            if isEditable {
                Menu {
                    Button("Keyboard Shortcut…", systemImage: "keyboard") { shortcutID = preset.id }
                    Button("Duplicate", systemImage: "plus.square.on.square") {
                        withAnimation(.spring(duration: 0.25)) { settings.data.duplicatePreset(preset.id) }
                    }
                    Button("Export…", systemImage: "square.and.arrow.up") {
                        PresetSharing.export(preset, layout: settings.data.layout(of: preset))
                    }
                    if !preset.isBuiltIn, let rename { Button("Rename…", systemImage: "pencil") { rename(preset) } }
                    if !preset.isBuiltIn, let delete {
                        Button("Delete…", systemImage: "trash", role: .destructive) { delete(preset) }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("Options for \(preset.name)")
                .popover(isPresented: Binding(
                    get: { shortcutID == preset.id }, set: { if !$0 { shortcutID = nil } })
                ) {
                    PresetShortcutEditor(settings: settings, preset: preset)
                }
            }
        }
    }
}

/// Ein Raster im Kleinen, nur zum Ansehen.
struct GridThumbnail: View {
    var layout: GridLayout

    var body: some View {
        GeometryReader { proxy in
            let metrics = GridMetrics(layout: layout, size: proxy.size, padding: 5, gap: 2)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.black.opacity(0.45))
                ForEach(layout.fields) { field in
                    let frame = metrics.frame(of: field.area)
                    RoundedRectangle(cornerRadius: min(7, min(frame.width, frame.height) / 3), style: .continuous)
                        .fill(field.function.tint.opacity(0.45))
                        .overlay {
                            FieldIcon(field: field, size: min(11, min(frame.width, frame.height) * 0.6))
                        }
                        .frame(width: frame.width, height: frame.height)
                        .offset(x: frame.minX, y: frame.minY)
                }
            }
        }
        .aspectRatio(125 / 80, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
