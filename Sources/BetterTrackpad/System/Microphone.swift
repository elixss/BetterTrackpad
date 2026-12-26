import CoreAudio
import Foundation

/// Ein Mikrofon, das sich stummschalten lässt.
struct Microphone: Identifiable {
    /// Auswahl „Alle Mikrofone“. Eine leere Auswahl heißt: das gerade benutzte.
    static let allID = "all"
    private static let levelsKey = "microphoneLevels"

    let device: AudioDevice
    let id: String
    let name: String

    private init(_ device: AudioDevice) {
        self.device = device
        id = device.uid
        name = device.name
    }

    static var available: [Microphone] { AudioDevice.inputs.map(Microphone.init) }

    /// Leer, wenn das gewählte Mikrofon nicht verbunden ist.
    static func selected(by selection: String) -> [Microphone] {
        switch selection {
        case "": return AudioDevice.defaultInput.map { [Microphone($0)] } ?? []
        case allID: return available
        default: return available.filter { $0.id == selection }
        }
    }

    /// `nil`, wenn das Mikrofon sich gar nicht regeln lässt.
    var isMuted: Bool? {
        let switchedOff = device.read(
            UInt32(0), kAudioDevicePropertyMute, kAudioObjectPropertyScopeInput)
        let level = level
        if switchedOff == nil, level == nil { return nil }
        return switchedOff == 1 || (level ?? 1) < 0.01
    }

    /// Pegel und Stummschalter hängen je nach Mikrofon zusammen: Stumm kann den Pegel auf
    /// null ziehen, und dort bliebe er. Deshalb wird immer beides gesetzt.
    func setMuted(_ mute: Bool) {
        var levels = UserDefaults.standard.dictionary(forKey: Self.levelsKey) as? [String: Double] ?? [:]
        if mute {
            if let level, level > 0.05 {
                levels[id] = level
                UserDefaults.standard.set(levels, forKey: Self.levelsKey)
            }
            setLevel(0)
            setSwitch(true)
        } else {
            setSwitch(false)
            // Nur anheben, wenn der Pegel wirklich unten ist.
            if (level ?? 1) < 0.05 { setLevel(levels[id] ?? 0.75) }
            setSwitch(false)
        }
    }

    private var level: Double? {
        device.read(Float32(0), AudioDevice.virtualMainVolume, kAudioObjectPropertyScopeInput)
            .map { Double($0) }
    }

    private func setLevel(_ level: Double) {
        device.write(Float32(level), AudioDevice.virtualMainVolume, kAudioObjectPropertyScopeInput)
    }

    private func setSwitch(_ mute: Bool) {
        device.write(UInt32(mute ? 1 : 0), kAudioDevicePropertyMute, kAudioObjectPropertyScopeInput)
    }
}
