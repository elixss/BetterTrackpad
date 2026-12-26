import Foundation

/// Schreibt Reglerwerte abseits des Haupt-Threads. Kommt ein neuer Wert, während
/// der alte noch geschrieben wird, zählt nur der neueste.
final class ValueWriter: @unchecked Sendable {
    private let queue = DispatchQueue(label: "BetterTrackpad.values", qos: .userInteractive)
    private let lock = NSLock()
    private var pending: Double?
    private let write: (Double) -> Void

    init(_ write: @escaping (Double) -> Void) {
        self.write = write
    }

    func set(_ value: Double) {
        let alreadyScheduled = lock.withLock { () -> Bool in
            defer { pending = value }
            return pending != nil
        }
        guard !alreadyScheduled else { return }
        queue.async { [self] in
            let value = lock.withLock { () -> Double? in
                defer { pending = nil }
                return pending
            }
            if let value { write(value) }
        }
    }
}
