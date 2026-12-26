import CoreAudio
import Foundation

/// Meldet, welche Mikrofone stumm sind. Core Audio benachrichtigt bei Änderungen,
/// auch wenn eine andere App stummschaltet; es läuft also kein Timer.
@MainActor
final class MicrophoneWatcher {
    /// Alle derzeit stummen Mikrofone, leer wenn keins stumm ist.
    var onChange: (([Microphone]) -> Void)?
    private var selections: Set<String> = []
    private let systemListeners = AudioListeners()
    private let deviceListeners = AudioListeners()

    /// Beobachtet das gerade benutzte Mikrofon und alle in Aktionen gewählten.
    func watch(macros: [MacroAction]) {
        let wanted = Set(macros.filter { $0.kind == .muteMicrophone }.map(\.parameter)).union([""])
        guard wanted != selections else { return }
        selections = wanted
        if systemListeners.isEmpty {
            let system = AudioObjectID(kAudioObjectSystemObject)
            for selector in [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultInputDevice] {
                systemListeners.add(system, selector, kAudioObjectPropertyScopeGlobal) { [weak self] in
                    self?.refreshDevices()
                }
            }
        }
        refreshDevices()
    }

    func unmuteAll() {
        mutedMicrophones.forEach { $0.setMuted(false) }
    }

    private var mutedMicrophones: [Microphone] {
        var muted: [String: Microphone] = [:]
        for selection in selections {
            let group = Microphone.selected(by: selection).filter { $0.isMuted != nil }
            // „Alle“ gilt erst als stumm, wenn wirklich keins mehr an ist.
            guard group.allSatisfy({ $0.isMuted == true }) else { continue }
            for microphone in group { muted[microphone.id] = microphone }
        }
        return muted.values.sorted { $0.name < $1.name }
    }

    private func refreshDevices() {
        deviceListeners.removeAll()
        let watched = Set(selections.flatMap { Microphone.selected(by: $0) }.map(\.device.id))
        for device in watched {
            for selector in [kAudioDevicePropertyMute, AudioDevice.virtualMainVolume] {
                deviceListeners.add(device, selector, kAudioObjectPropertyScopeInput) { [weak self] in
                    self?.report()
                }
            }
        }
        report()
    }

    private func report() {
        onChange?(mutedMicrophones)
    }
}
