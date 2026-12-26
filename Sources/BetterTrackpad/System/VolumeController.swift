import CoreAudio

/// Lautstärke und Stummschaltung der aktuellen Ausgabe.
enum VolumeController {
    static var volume: Double? {
        get {
            AudioDevice.defaultOutput?
                .read(Float32(0), AudioDevice.virtualMainVolume, kAudioObjectPropertyScopeOutput)
                .map { Double($0) }
        }
        set {
            guard let newValue else { return }
            AudioDevice.defaultOutput?.write(
                Float32(newValue), AudioDevice.virtualMainVolume, kAudioObjectPropertyScopeOutput)
        }
    }

    static var isMuted: Bool {
        get {
            AudioDevice.defaultOutput?
                .read(UInt32(0), kAudioDevicePropertyMute, kAudioObjectPropertyScopeOutput) == 1
        }
        set {
            AudioDevice.defaultOutput?.write(
                UInt32(newValue ? 1 : 0), kAudioDevicePropertyMute, kAudioObjectPropertyScopeOutput)
        }
    }
}
