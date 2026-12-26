import AppKit
import CoreServices

/// Hält die eigenen Presets als Dateien bereit und übernimmt, was jemand daran ändert. So
/// kann auch ein Agent ohne MCP sie bearbeiten.
@MainActor
final class PresetFolder {
    nonisolated static let standard = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Better Trackpad/Presets", isDirectory: true)
    static let errorFile = "Errors.txt"

    /// Stand nach dem letzten Abgleich. Daran zeigt sich, welche Seite sich geändert hat,
    /// auch wenn die App inzwischen nicht lief.
    private struct Synced: Codable {
        var file: String
        var document: PresetDocument
    }

    private struct State: Codable {
        var presets: [String: Synced] = [:]
        /// Inhalt abgelehnter Dateien, damit nicht jedes Mal neu gefragt wird.
        var declined: [String: PresetDocument] = [:]
    }

    let url: URL
    /// Name des Presets, das aus einer Datei kam.
    var onChange: ((String) -> Void)?
    private let settings: AppSettings
    private let key = "presetFolder"
    private var state: State
    private var stream: FSEventStreamRef?
    private var isSyncing = false
    private var needsSync = false
    private var pending: DispatchWorkItem?

    init(settings: AppSettings, url: URL = standard) {
        self.settings = settings
        self.url = url
        state = UserDefaults.standard.data(forKey: key)
            .flatMap { try? JSONDecoder().decode(State.self, from: $0) } ?? State()
    }

    func start() {
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        write(Data(PresetGuide.text.utf8), to: "README.txt")
        watch()
        syncSoon(after: 0)
    }

    func syncSoon(after delay: Double = 0.4) {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in Task { await self?.sync() } }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    // MARK: - Abgleich

    func sync() async {
        guard !isSyncing else {
            needsSync = true
            return
        }
        isSyncing = true
        repeat {
            needsSync = false
            await syncOnce()
        } while needsSync
        isSyncing = false
    }

    private func syncOnce() async {
        // Ein verschwundener Ordner heißt nicht, dass alle Presets weg sollen.
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        var errors: [String: String] = [:]
        // Dateien, die nicht überschrieben werden dürfen, weil ihr Inhalt noch zu retten ist.
        var broken: Set<String> = []
        for file in files() {
            do {
                try await read(file)
            } catch {
                errors[file] = error.localizedDescription
                broken.insert(file)
            }
        }
        writePresets(except: broken)
        report(errors)
        if let encoded = try? JSONEncoder().encode(state) { UserDefaults.standard.set(encoded, forKey: key) }
    }

    private func files() -> [String] {
        let keys: Set<URLResourceKey> = [.isRegularFileKey]
        let all = (try? FileManager.default.contentsOfDirectory(
            at: url, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles)) ?? []
        return all.filter {
            $0.pathExtension.lowercased() == "json" && (try? $0.resourceValues(forKeys: keys).isRegularFile) == true
        }
        .map(\.lastPathComponent).sorted()
    }

    private func read(_ file: String) async throws {
        let path = url.appendingPathComponent(file)
        let size = (try FileManager.default.attributesOfItem(atPath: path.path)[.size] as? Int) ?? 0
        guard size <= PresetDocument.maximumSize else { throw PresetDocument.Problem("The file is too large.") }
        var document = try PresetDocument(data: Data(contentsOf: path))
        // Eine kopierte Datei trägt noch die ID des Originals.
        if let id = document.id, let known = state.presets[id], known.file != file,
           FileManager.default.fileExists(atPath: url.appendingPathComponent(known.file).path) {
            document.id = nil
        }
        if let id = document.id, let known = state.presets[id] {
            guard settings.data.presets.contains(where: { $0.id == id }) else {
                // In der App gelöscht.
                state.presets[id] = nil
                try? FileManager.default.removeItem(at: path)
                return
            }
            state.presets[id]?.file = file
            guard document != known.document else { return }
        }
        // Ohne Aufzeichnung, aber gleich: etwa nach dem Zurücksetzen der Einstellungen.
        if let id = document.id, let preset = settings.data.presets.first(where: { $0.id == id }),
           PresetDocument(preset, layout: preset.layout) == document {
            state.presets[id] = Synced(file: file, document: document)
            return
        }
        guard state.declined[file] != document else {
            throw PresetDocument.Problem("The user did not allow the actions in this preset.")
        }
        let layout = try document.layout(presets: settings.data.allPresets, strict: true)
        guard await ActionReview.approves(layout, in: settings.data, from: .agent) else {
            state.declined[file] = document
            throw PresetDocument.Problem("The user did not allow the actions in this preset.")
        }
        state.declined[file] = nil
        adopt(document, layout, from: file)
    }

    private func adopt(_ document: PresetDocument, _ layout: GridLayout, from file: String) {
        settings.backUpForAgent()
        let name = document.trimmedName
        var data = settings.data
        let id: String
        if let known = document.id, let index = data.presets.firstIndex(where: { $0.id == known }) {
            id = known
            data.replacePreset(at: index, name: name, layout: layout)
        } else {
            let wanted = document.id ?? ""
            id = wanted.isEmpty || data.allPresets.contains { $0.id == wanted } ? UUID().uuidString : wanted
            data.presets.append(GridPreset(id: id, name: data.freeName(name), layout: layout))
        }
        settings.data = data
        // Das leere Dokument sorgt dafür, dass die Datei gleich in einheitlicher Form entsteht.
        state.presets[id] = Synced(
            file: file, document: PresetDocument(name: "", columns: 0, rows: 0, fields: []))
        onChange?(name)
    }

    private func writePresets(except broken: Set<String>) {
        let presets = settings.data.presets
        for (id, synced) in state.presets where !presets.contains(where: { $0.id == id }) {
            // Ein Fehler in der Datei ändert nichts daran, dass das Preset gelöscht wurde.
            try? FileManager.default.removeItem(at: url.appendingPathComponent(synced.file))
            state.presets[id] = nil
        }
        for preset in presets {
            let document = PresetDocument(preset, layout: preset.layout)
            let known = state.presets[preset.id]
            let exists = known.map {
                FileManager.default.fileExists(atPath: url.appendingPathComponent($0.file).path)
            } ?? false
            if let known, exists, known.document == document || broken.contains(known.file) { continue }
            var file = known?.file ?? freeFile(for: preset.name)
            // Wer das Preset umbenennt, findet es auch im Ordner unter dem neuen Namen.
            if let known, exists, !known.document.name.isEmpty, known.document.name != preset.name {
                file = freeFile(for: preset.name)
                try? FileManager.default.removeItem(at: url.appendingPathComponent(known.file))
            }
            guard write(document.data, to: file) else { continue }
            state.presets[preset.id] = Synced(file: file, document: document)
        }
    }

    private func freeFile(for name: String) -> String {
        var base = name.components(separatedBy: CharacterSet(charactersIn: "/:\\\0\n")).joined(separator: "-")
        while base.hasPrefix(".") { base.removeFirst() }
        if base.isEmpty { base = "Preset" }
        let taken = Set(state.presets.values.map { $0.file.lowercased() } + files().map { $0.lowercased() })
        let names = [base] + (2...999).map { "\(base) \($0)" }
        return (names.first { !taken.contains("\($0).json".lowercased()) } ?? UUID().uuidString) + ".json"
    }

    /// Steht neben den Dateien, damit ein Agent seinen Fehler findet.
    private func report(_ errors: [String: String]) {
        let file = url.appendingPathComponent(Self.errorFile)
        guard !errors.isEmpty else {
            if FileManager.default.fileExists(atPath: file.path) { try? FileManager.default.removeItem(at: file) }
            return
        }
        let lines = errors.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }
        write(Data((lines.joined(separator: "\n") + "\n").utf8), to: Self.errorFile)
    }

    @discardableResult
    private func write(_ data: Data, to file: String) -> Bool {
        let path = url.appendingPathComponent(file)
        guard (try? Data(contentsOf: path)) != data else { return true }
        return (try? data.write(to: path, options: .atomic)) != nil
    }

    // MARK: - Beobachten

    /// Meldet auch Änderungen am Inhalt einer Datei. Im Leerlauf kostet das nichts.
    private func watch() {
        guard stream == nil else { return }
        var context = FSEventStreamContext(
            version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil,
            copyDescription: nil)
        let flags = kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagIgnoreSelf
        guard let stream = FSEventStreamCreate(
            nil,
            { _, info, _, _, _, _ in
                guard let info else { return }
                let folder = Unmanaged<PresetFolder>.fromOpaque(info).takeUnretainedValue()
                MainActor.assumeIsolated { folder.syncSoon() }
            },
            &context, [url.path] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.2,
            FSEventStreamCreateFlags(flags))
        else { return }
        FSEventStreamSetDispatchQueue(stream, .main)
        FSEventStreamStart(stream)
        self.stream = stream
    }

    func stop() {
        pending?.cancel()
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        self.stream = nil
    }
}

extension SettingsData {
    /// Ungespeicherte Änderungen gehen dabei verloren, sonst verdeckten sie die neue Fassung.
    mutating func replacePreset(at index: Int, name: String, layout: GridLayout) {
        let id = presets[index].id
        presets[index].layout = layout
        drafts[id] = nil
        if presets[index].name != name { renamePreset(id, to: name) }
    }
}
