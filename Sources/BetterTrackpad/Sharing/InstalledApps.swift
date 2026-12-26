import AppKit

@MainActor
enum InstalledApps {
    /// Hier liegen Apps gewöhnlich. Alles andere ist verdächtig, siehe `ActionReview`.
    static let folders = [
        "/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities",
        "/System/Library/CoreServices/Applications", NSHomeDirectory() + "/Applications",
    ]

    static var all: [(name: String, path: String)] {
        let files = FileManager.default
        return folders.flatMap { folder in
            ((try? files.contentsOfDirectory(atPath: folder)) ?? []).filter { $0.hasSuffix(".app") }.map {
                (name: String($0.dropLast(4)), path: folder + "/" + $0)
            }
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Pfad zu einem Pfad, Namen oder Bundle Identifier.
    static func path(for value: String) -> String? {
        if value.hasPrefix("/") || value.hasPrefix("~") {
            let path = (NSString(string: value).expandingTildeInPath as NSString).standardizingPath
            return path.hasSuffix(".app") && FileManager.default.fileExists(atPath: path) ? path : nil
        }
        let name = value.hasSuffix(".app") ? String(value.dropLast(4)) : value
        let apps = all
        if let app = apps.first(where: { $0.name.compare(name, options: .caseInsensitive) == .orderedSame })
            ?? apps.first(where: {
                FileManager.default.displayName(atPath: $0.path)
                    .replacingOccurrences(of: ".app", with: "").compare(name, options: .caseInsensitive) == .orderedSame
            }) {
            return app.path
        }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: value)?.path
    }

    static func isInUsualPlace(_ path: String) -> Bool {
        let real = URL(fileURLWithPath: path).resolvingSymlinksInPath().path
        // System-Apps liegen in Wirklichkeit in einem versiegelten Volume.
        return folders.contains { real.hasPrefix($0 + "/") } || real.hasPrefix("/System/")
    }
}
