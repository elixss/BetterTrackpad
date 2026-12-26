import Foundation

/// Kurzbefehle über das mitgelieferte Kommandozeilenprogramm von macOS.
enum SiriShortcuts {
    private static let tool = URL(fileURLWithPath: "/usr/bin/shortcuts")

    /// Die Namen aller Kurzbefehle, alphabetisch.
    static func names() async -> [String] {
        await Task.detached(priority: .userInitiated) {
            let process = Process()
            process.executableURL = tool
            process.arguments = ["list"]
            let output = Pipe()
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            guard (try? process.run()) != nil else { return [] }
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return String(decoding: data, as: UTF8.self)
                .split(separator: "\n").map(String.init)
                .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        }.value
    }

    static func run(_ name: String, onFailure: @escaping @MainActor () -> Void) {
        CommandLineTool.run(tool.path, ["run", name]) { if !$0 { onFailure() } }
    }
}
