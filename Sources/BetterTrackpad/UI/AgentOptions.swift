import AppKit
import SwiftUI

/// Wie Agenten die App anpassen dürfen: über MCP oder direkt an den Preset-Dateien. Steht in
/// den Einstellungen und in der Einführung.
struct AgentOptions: View {
    @ObservedObject var settings: AppSettings
    @State private var copied: Setup?

    enum Setup: CaseIterable {
        case claude, codex, other

        var title: String {
            switch self {
            case .claude: return "Claude Code"
            case .codex: return "Codex"
            case .other: return String(localized: "Other (JSON)")
            }
        }

        /// Befehl fürs Terminal oder Eintrag für die Einstellungen anderer Agenten.
        var text: String {
            let path = Bundle.main.executablePath ?? ""
            let quoted = "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
            switch self {
            case .claude: return "claude mcp add --scope user better-trackpad -- \(quoted) \(AgentRelay.argument)"
            case .codex: return "codex mcp add better-trackpad -- \(quoted) \(AgentRelay.argument)"
            case .other:
                let entry = ["mcpServers": ["better-trackpad": [
                    "command": path, "args": [AgentRelay.argument],
                ] as [String: Any]]]
                let data = try? JSONSerialization.data(
                    withJSONObject: entry, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
                return data.map { String(decoding: $0, as: UTF8.self) } ?? ""
            }
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 12) {
                Toggle(isOn: $settings.data.agentAccess) {
                    HStack(spacing: 8) {
                        Text("Let agents personalize Better Trackpad").font(.headline)
                        MaturityBadge(text: "Alpha", tint: .red)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .toggleStyle(.switch)
                note("Works with Claude Code, Codex and other agents that support MCP. They can change your presets and gesture settings. New terminal commands always need your permission.")
                if settings.data.agentAccess {
                    HStack(spacing: 8) {
                        Text("Copy setup for")
                        ForEach(Setup.allCases, id: \.self) { setup in
                            Button { copy(setup.text, setup) } label: {
                                Label(setup.title, systemImage: copied == setup ? "checkmark" : "doc.on.doc")
                            }
                        }
                    }
                    .cardButton()
                    .controlSize(.small)
                    note("Paste the Claude Code or Codex command into Terminal once.")
                }
            }
            .panel()

            VStack(alignment: .leading, spacing: 12) {
                Text("Without MCP: Edit the Files").font(.headline)
                note("An agent can also edit your own presets as files. Changes apply right away, and the README in the folder explains the format.")
                Text(verbatim: (PresetFolder.standard.path as NSString).abbreviatingWithTildeInPath)
                    .font(.system(.callout, design: .monospaced))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Button("Show in Finder") {
                        try? FileManager.default.createDirectory(
                            at: PresetFolder.standard, withIntermediateDirectories: true)
                        NSWorkspace.shared.open(PresetFolder.standard)
                    }
                    Button("Copy Path") { copy(PresetFolder.standard.path, nil) }
                }
                .cardButton()
                .controlSize(.small)
            }
            .panel()

            if settings.canUndoAgentChanges {
                HStack {
                    note("Presets and settings go back to how they were before an agent last changed them. Your own changes since then are lost too.")
                    Spacer()
                    Button("Undo Agent Changes") { settings.undoAgentChanges() }.cardButton()
                }
                .panel()
            }
        }
    }

    private func note(_ text: LocalizedStringKey) -> some View {
        Text(text).font(.callout).foregroundStyle(.subdued)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func copy(_ text: String, _ setup: Setup?) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copied = setup
    }
}

private extension View {
    func panel() -> some View {
        padding(16).frame(maxWidth: .infinity, alignment: .leading).card(cornerRadius: 22)
    }
}
