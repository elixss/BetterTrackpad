import CoreAudio
import Foundation

/// Meldet, ob der Ton der aktuellen Ausgabe stumm ist, auch wenn eine andere App oder
/// eine Taste ihn stummschaltet.
@MainActor
final class SoundWatcher {
    var onChange: ((Bool) -> Void)?
    private let systemListeners = AudioListeners()
    private let deviceListeners = AudioListeners()

    func start() {
        guard systemListeners.isEmpty else { return }
        systemListeners.add(
            AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice,
            kAudioObjectPropertyScopeGlobal
        ) { [weak self] in self?.refreshDevice() }
        refreshDevice()
    }

    private func refreshDevice() {
        deviceListeners.removeAll()
        if let device = AudioDevice.defaultOutput {
            deviceListeners.add(
                device.id, kAudioDevicePropertyMute, kAudioObjectPropertyScopeOutput
            ) { [weak self] in self?.report() }
        }
        report()
    }

    private func report() {
        onChange?(VolumeController.isMuted)
    }
}
