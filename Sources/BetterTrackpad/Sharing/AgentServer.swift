import Foundation

/// Nimmt in der App die Verbindungen der `AgentRelay`-Prozesse an, solange der Nutzer das
/// erlaubt.
@MainActor
final class AgentServer {
    private let handler: AgentProtocol
    private let path: String
    private var listener: DispatchSourceRead?
    private var connections: Set<Int32> = []
    private static let maximumConnections = 16

    init(tools: AgentTools, path: String = AgentSocket.path) {
        handler = AgentProtocol(tools: tools)
        self.path = path
    }

    func setEnabled(_ enabled: Bool) {
        guard enabled != (listener != nil) else { return }
        enabled ? start() : stop()
    }

    private func start() {
        let folder = (path as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        guard let descriptor = AgentSocket.open() else { return }
        // Bleibt nach einem Absturz liegen und belegte sonst den Platz.
        unlink(path)
        guard AgentSocket.withAddress(path, { bind(descriptor, $0, $1) }), chmod(path, 0o600) == 0,
              listen(descriptor, 8) == 0
        else {
            close(descriptor)
            return
        }
        let source = DispatchSource.makeReadSource(fileDescriptor: descriptor, queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.accept(from: descriptor) }
        }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        listener = source
    }

    func stop() {
        guard let listener else { return }
        listener.cancel()
        self.listener = nil
        unlink(path)
        // Beendet das blockierende Lesen, danach schließt jede Verbindung sich selbst.
        connections.forEach { shutdown($0, SHUT_RDWR) }
    }

    private func accept(from descriptor: Int32) {
        let connection = Darwin.accept(descriptor, nil, nil)
        guard connection >= 0 else { return }
        var user = uid_t()
        var group = gid_t()
        guard connections.count < Self.maximumConnections,
              getpeereid(connection, &user, &group) == 0, user == getuid()
        else {
            close(connection)
            return
        }
        var on: Int32 = 1
        setsockopt(connection, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        _ = fcntl(connection, F_SETFD, FD_CLOEXEC)
        connections.insert(connection)
        let handler = handler
        Thread.detachNewThread { [weak self] in
            // Eine Anfrage nach der anderen, damit sich Änderungen nicht überholen.
            AgentSocket.readLines(from: connection) { line in
                let done = DispatchSemaphore(value: 0)
                let answer = Answer()
                Task { @MainActor in
                    answer.data = await handler.respond(to: line)
                    done.signal()
                }
                done.wait()
                guard let data = answer.data else { return true }
                return AgentSocket.write(data + [0x0A], to: connection)
            }
            DispatchQueue.main.async {
                // Erst austragen, dann schließen: Die Nummer wird sofort neu vergeben.
                self?.connections.remove(connection)
                close(connection)
            }
        }
    }

    private final class Answer: @unchecked Sendable { var data: Data? }
}
