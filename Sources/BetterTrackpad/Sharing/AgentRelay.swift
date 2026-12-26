import AppKit

/// Der Prozess, den ein Agent mit `--mcp` startet. Er reicht nur weiter: Die Einstellungen
/// gehören der laufenden App, und die entscheidet auch, was erlaubt ist.
enum AgentRelay {
    static let argument = "--mcp"

    static func run() -> Never {
        // Schließt der Agent seine Seite, soll das Schreiben nur fehlschlagen.
        signal(SIGPIPE, SIG_IGN)
        guard let descriptor = connect() else { refuse() }
        let output = Thread {
            var chunk = [UInt8](repeating: 0, count: 65536)
            while true {
                let count = read(descriptor, &chunk, chunk.count)
                if count < 0, errno == EINTR { continue }
                guard count > 0, AgentSocket.write(Data(chunk[0..<count]), to: STDOUT_FILENO) else { exit(0) }
            }
        }
        output.start()
        var chunk = [UInt8](repeating: 0, count: 65536)
        while true {
            let count = read(STDIN_FILENO, &chunk, chunk.count)
            if count < 0, errno == EINTR { continue }
            guard count > 0, AgentSocket.write(Data(chunk[0..<count]), to: descriptor) else { break }
        }
        // Der Agent ist fertig. Offene Antworten kommen noch, danach schließt die App.
        shutdown(descriptor, SHUT_WR)
        while true { sleep(60) }
    }

    /// Aus Sicht dieses Prozesses, der dieselben Einstellungen liest wie die App.
    private static var isAllowed: Bool {
        UserDefaults.standard.data(forKey: "settings")
            .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }?["agentAccess"] as? Bool == true
    }

    private static func connect() -> Int32? {
        if let descriptor = tryConnect() { return descriptor }
        guard isAllowed else { return nil }
        // Die App läuft nicht: ohne Fokus starten und kurz warten.
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-g", Bundle.main.bundlePath]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
        for _ in 0..<50 {
            usleep(100_000)
            if let descriptor = tryConnect() { return descriptor }
        }
        return nil
    }

    private static func tryConnect() -> Int32? {
        guard let descriptor = AgentSocket.open() else { return nil }
        if AgentSocket.withAddress(AgentSocket.path, { Darwin.connect(descriptor, $0, $1) }) { return descriptor }
        close(descriptor)
        return nil
    }

    /// Beantwortet alles mit dem Grund, statt stumm zu enden: So kann der Agent helfen.
    private static func refuse() -> Never {
        let reason = isAllowed
            ? "Better Trackpad could not be started. Ask the user to open the app."
            : "Agent access is turned off. Ask the user to turn it on in Better Trackpad under Settings > Agents."
        let message = reason + " You can also edit the preset files in \(PresetFolder.standard.path); "
            + "README.txt there explains the format."
        AgentSocket.readLines(from: STDIN_FILENO) { line in
            guard let request = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                  let id = request["id"], request["method"] is String
            else { return true }
            let answer: [String: Any] = [
                "jsonrpc": "2.0", "id": id, "error": ["code": -32603, "message": message] as [String: Any],
            ]
            guard var data = try? JSONSerialization.data(withJSONObject: answer) else { return true }
            data.append(0x0A)
            return AgentSocket.write(data, to: STDOUT_FILENO)
        }
        exit(0)
    }
}
