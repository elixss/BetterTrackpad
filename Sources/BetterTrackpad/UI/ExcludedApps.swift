import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Apps, in denen keine Geste etwas auslöst, etwa Spiele oder Zeichenprogramme.
struct ExcludedApps: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if settings.data.excludedApps.isEmpty {
                Text("No apps yet. Your gestures work everywhere.")
                    .foregroundStyle(.subdued)
                    .frame(maxWidth: .infinity, minHeight: 44)
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(settings.data.excludedApps, id: \.self, content: row)
                    }
                    // Der Scrollbalken soll keinen Knopf verdecken.
                    .padding(.trailing, 14)
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: 180)
                .fixedSize(horizontal: false, vertical: settings.data.excludedApps.count < 5)
            }
            Menu {
                ForEach(Self.running(except: settings.data.excludedApps), id: \.bundleIdentifier) { app in
                    Button { add(app.bundleIdentifier) } label: {
                        Label {
                            Text(verbatim: app.localizedName ?? "")
                        } icon: {
                            if let icon = app.icon { Image(nsImage: icon) }
                        }
                    }
                }
                Divider()
                Button("Choose App…", action: choose)
            } label: {
                Label("Add App", systemImage: "plus")
            }
            .cardButton()
            .fixedSize()
        }
    }

    private func row(_ id: String) -> some View {
        let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
        return HStack(spacing: 10) {
            if let url {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 24, height: 24)
            } else {
                Image(systemName: "app.dashed").frame(width: 24, height: 24)
            }
            Text(verbatim: url.map(Self.name) ?? id).lineLimit(1)
            Spacer()
            Button {
                withAnimation(.spring(duration: 0.25)) { settings.data.excludedApps.removeAll { $0 == id } }
            } label: {
                Image(systemName: "xmark.circle.fill").foregroundStyle(.subdued)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Remove \(url.map(Self.name) ?? id)"))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private static func name(_ url: URL) -> String {
        FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }

    /// Was gerade läuft, ist meist gemeint.
    private static func running(except excluded: [String]) -> [NSRunningApplication] {
        var seen = Set(excluded + [Bundle.main.bundleIdentifier ?? ""])
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .filter { app in app.bundleIdentifier.map { seen.insert($0).inserted } ?? false }
            .sorted { ($0.localizedName ?? "").localizedStandardCompare($1.localizedName ?? "") == .orderedAscending }
    }

    private func add(_ id: String?) {
        guard let id, id != Bundle.main.bundleIdentifier, !settings.data.excludedApps.contains(id) else { return }
        withAnimation(.spring(duration: 0.25)) { settings.data.excludedApps.append(id) }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.prompt = String(localized: "Choose")
        guard panel.runModal() == .OK else { return }
        for url in panel.urls { add(Bundle(url: url)?.bundleIdentifier) }
    }
}
