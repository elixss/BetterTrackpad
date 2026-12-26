import AppKit
import UniformTypeIdentifiers

/// Presets als Datei weitergeben und übernehmen.
@MainActor
enum PresetSharing {
    static let fileExtension = "trackpadpreset"
    private static var type: UTType { UTType(filenameExtension: fileExtension, conformingTo: .json) ?? .json }

    static func export(_ preset: GridPreset, layout: GridLayout) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [type]
        panel.nameFieldStringValue = preset.name.replacingOccurrences(of: "/", with: "-") + "." + fileExtension
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try document(preset, layout: layout).data.write(to: url, options: .atomic)
        } catch {
            show(error, title: String(localized: "The preset couldn't be exported"))
        }
    }

    /// Ohne ID: Beim Empfänger ist es ein neues Preset.
    static func document(_ preset: GridPreset, layout: GridLayout) -> PresetDocument {
        PresetDocument(preset, layout: layout, includesID: false).withoutReferences()
    }

    static func chooseAndImport(into settings: AppSettings) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [type, .json]
        panel.allowsMultipleSelection = true
        panel.prompt = String(localized: "Import")
        guard panel.runModal() == .OK else { return }
        let urls = panel.urls
        Task { await importFiles(urls, into: settings) }
    }

    static func importFiles(_ urls: [URL], into settings: AppSettings) async {
        for url in urls {
            do {
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard size <= PresetDocument.maximumSize else {
                    throw PresetDocument.Problem("The file is too large.")
                }
                try await add(PresetDocument(data: Data(contentsOf: url)), to: settings)
            } catch {
                show(error, title: String(localized: "“\(url.lastPathComponent)” couldn't be imported"))
            }
        }
    }

    /// Legt das Preset an und wählt es aus, sofern der Nutzer heiklen Aktionen zustimmt.
    static func add(_ document: PresetDocument, to settings: AppSettings) async throws {
        let layout = try document.layout(presets: settings.data.allPresets, strict: false)
        guard await ActionReview.approves(layout, in: settings.data, from: .file) else { return }
        var data = settings.data
        let preset = GridPreset(name: data.freeName(document.trimmedName), layout: layout)
        data.presets.append(preset)
        data.presetID = preset.id
        settings.data = data
    }

    private static func show(_ error: Error, title: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = error.localizedDescription
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
