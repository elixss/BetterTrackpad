import Foundation

/// Spult im gerade laufenden Titel oder Film.
///
/// Seit macOS 15.4 dürfen nur Systemprogramme die aktuelle Wiedergabe lesen. Der
/// mitgelieferte mediaremote-adapter läuft deshalb in Apples eigenem Perl.
/// Ein Prozess startet nur, wenn eine Mediengeste beginnt oder endet.
enum MediaController {
    struct NowPlaying: Decodable, Sendable {
        var title: String?
        var duration: Double?
        var elapsedTime: Double?
        var elapsedTimeNow: Double?

        var position: Double { elapsedTimeNow ?? elapsedTime ?? 0 }

        /// Zum Üben im Tutorial und für Bildschirmfotos.
        static let sample = NowPlaying(title: String(localized: "Sample Movie"), duration: 7_260, elapsedTime: 2_520)
    }

    /// Ruft `completion` auf dem Haupt-Thread auf; `nil`, wenn sich nicht spulen lässt.
    static func nowPlaying(_ completion: @escaping @MainActor (NowPlaying?) -> Void) {
        run(["get", "--now", "--no-artwork"]) { data in
            let info: NowPlaying? = data.flatMap { try? JSONDecoder().decode(NowPlaying?.self, from: $0) }
            let seekable = (info?.duration ?? 0) > 1 ? info : nil
            DispatchQueue.main.async { completion(seekable) }
        }
    }

    static func seek(to seconds: Double) {
        run(["seek", String(Int(max(seconds, 0) * 1_000_000))]) { _ in }
    }

    /// Die Nummern stammen aus MediaRemote (`MRMediaRemoteCommand`).
    static func send(_ key: KeySender.MediaKey, onFailure: @escaping @MainActor () -> Void) {
        let command = switch key {
        case .playPause: 2
        case .next: 4
        case .previous: 5
        }
        run(["send", String(command)]) { data in
            if data == nil { DispatchQueue.main.async { onFailure() } }
        }
    }

    private static func run(
        _ arguments: [String], completion: @escaping @Sendable (Data?) -> Void
    ) {
        guard let resources = Bundle.main.resourceURL else { return completion(nil) }
        let script = resources.appendingPathComponent("mediaremote-adapter.pl").path
        let framework = Bundle.main.bundleURL
            .appendingPathComponent("Contents/Frameworks/MediaRemoteAdapter.framework").path

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = [script, framework] + arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice

        DispatchQueue.global(qos: .userInitiated).async {
            do { try process.run() } catch { return completion(nil) }
            // Hängt der Adapter, nicht ewig warten.
            DispatchQueue.global().asyncAfter(deadline: .now() + 2) {
                if process.isRunning { process.terminate() }
            }
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            completion(process.terminationStatus == 0 ? data : nil)
        }
    }
}
