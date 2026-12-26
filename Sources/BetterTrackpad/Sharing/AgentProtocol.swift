import Foundation

/// JSON-RPC nach MCP. Spricht die zustandslose Fassung von 2026 und die älteren mit
/// `initialize`, denn viele Agenten kennen nur die.
@MainActor
final class AgentProtocol {
    static let modern = "2026-07-28"
    private static let legacy = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]
    private static let meta = "io.modelcontextprotocol/"
    private static let instructions = """
        Personalizes Better Trackpad, a Mac app that turns areas of the trackpad into actions and controls. \
        Start with get_overview. Editing a built-in preset creates a personal copy. Use the returned ID \
        for subsequent changes. Users can undo everything you change in the app's settings.
        """

    private let tools: AgentTools

    init(tools: AgentTools) { self.tools = tools }

    private struct Failure: Error {
        var code: Int
        var message: String
        var data: [String: Any]?
    }

    /// `nil` bei Benachrichtigungen, die nie eine Antwort bekommen.
    func respond(to line: Data) async -> Data? {
        guard let object = try? JSONSerialization.jsonObject(with: line) else {
            return encode(["error": ["code": -32700, "message": "Parse error"]], id: NSNull())
        }
        guard let request = object as? [String: Any], let method = request["method"] as? String else {
            // Antworten auf Fragen, die wir nie stellen, bleiben unbeantwortet.
            let isResponse = (object as? [String: Any]).map { $0["result"] != nil || $0["error"] != nil } ?? false
            return isResponse ? nil : encode(["error": ["code": -32600, "message": "Invalid request"]], id: NSNull())
        }
        guard let id = request["id"], !(id is NSNull) else { return nil }
        do {
            let params = request["params"] ?? [String: Any]()
            guard let params = params as? [String: Any] else {
                throw Failure(code: -32602, message: "'params' must be an object")
            }
            return encode(["result": try await result(of: method, params)], id: id)
        } catch let failure as Failure {
            var error: [String: Any] = ["code": failure.code, "message": failure.message]
            error["data"] = failure.data
            return encode(["error": error], id: id)
        } catch {
            return encode(["error": ["code": -32603, "message": error.localizedDescription]], id: id)
        }
    }

    private func encode(_ body: [String: Any], id: Any) -> Data? {
        let message = body.merging(["jsonrpc": "2.0", "id": id]) { $1 }
        return try? JSONSerialization.data(withJSONObject: message, options: [.sortedKeys, .withoutEscapingSlashes])
    }

    private func result(of method: String, _ params: [String: Any]) async throws -> [String: Any] {
        let isModern = try checkVersion(method, params)
        var result: [String: Any]
        switch method {
        case "initialize" where !isModern:
            let wanted = params["protocolVersion"] as? String ?? ""
            return [
                "protocolVersion": Self.legacy.contains(wanted) ? wanted : Self.legacy[0],
                "capabilities": ["tools": [String: Any]()], "serverInfo": serverInfo,
                "instructions": Self.instructions,
            ]
        case "ping" where !isModern:
            return [:]
        case "server/discover":
            result = [
                "supportedVersions": [Self.modern], "capabilities": ["tools": [String: Any]()],
                "instructions": Self.instructions, "ttlMs": 0, "cacheScope": "private",
            ]
        case "tools/list":
            result = ["tools": AgentTools.definitions, "ttlMs": 0, "cacheScope": "private"]
        case "tools/call":
            result = try await call(params)
        default:
            throw Failure(code: -32601, message: "Method not found: \(method)")
        }
        guard isModern else {
            result["ttlMs"] = nil
            result["cacheScope"] = nil
            return result
        }
        result["resultType"] = "complete"
        result["_meta"] = [Self.meta + "serverInfo": serverInfo]
        return result
    }

    /// Neue Anfragen nennen ihre Fassung selbst, alte haben sie mit `initialize` vereinbart.
    private func checkVersion(_ method: String, _ params: [String: Any]) throws -> Bool {
        let meta = params["_meta"] as? [String: Any]
        guard let version = meta?[Self.meta + "protocolVersion"] else {
            guard method != "server/discover" else {
                throw Failure(code: -32602, message: "'_meta' must contain '\(Self.meta)protocolVersion'")
            }
            return false
        }
        guard let version = version as? String else {
            throw Failure(code: -32602, message: "'\(Self.meta)protocolVersion' must be a string")
        }
        guard version == Self.modern else {
            throw Failure(
                code: -32022, message: "Unsupported protocol version",
                data: ["supported": [Self.modern], "requested": version])
        }
        guard meta?[Self.meta + "clientCapabilities"] is [String: Any] else {
            throw Failure(code: -32602, message: "'_meta' must contain '\(Self.meta)clientCapabilities'")
        }
        return true
    }

    private func call(_ params: [String: Any]) async throws -> [String: Any] {
        guard let name = params["name"] as? String else {
            throw Failure(code: -32602, message: "'name' must be a string")
        }
        guard let arguments = (params["arguments"] ?? [String: Any]()) as? [String: Any] else {
            throw Failure(code: -32602, message: "'arguments' must be an object")
        }
        guard AgentTools.names.contains(name) else {
            throw Failure(code: -32602, message: "Unknown tool: \(name)")
        }
        do {
            let text = try await tools.call(name, arguments)
            return ["content": [["type": "text", "text": text]]]
        } catch {
            return ["content": [["type": "text", "text": error.localizedDescription]], "isError": true]
        }
    }

    private var serverInfo: [String: Any] {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        return ["name": "better-trackpad", "title": "Better Trackpad", "version": version ?? "0"]
    }
}
