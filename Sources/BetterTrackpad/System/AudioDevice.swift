import CoreAudio

/// Lesen und Schreiben von Core-Audio-Eigenschaften eines Geräts.
struct AudioDevice {
    /// Die Hauptlautstärke, die auch die Lautstärketasten benutzen ('vmvc').
    static let virtualMainVolume: AudioObjectPropertySelector = 0x766D_7663

    var id: AudioObjectID

    static var defaultOutput: AudioDevice? { systemDevice(kAudioHardwarePropertyDefaultOutputDevice) }
    static var defaultInput: AudioDevice? { systemDevice(kAudioHardwarePropertyDefaultInputDevice) }

    /// Alle angeschlossenen Geräte mit Mikrofon.
    static var inputs: [AudioDevice] {
        var address = address(kAudioHardwarePropertyDevices, kAudioObjectPropertyScopeGlobal)
        let system = AudioObjectID(kAudioObjectSystemObject)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.map(AudioDevice.init).filter { device in
            var streams = Self.address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput)
            var size: UInt32 = 0
            return AudioObjectGetPropertyDataSize(device.id, &streams, 0, nil, &size) == noErr
                && size > 0 && !device.uid.isEmpty
        }
    }

    /// Bleibt nach Neustart und erneutem Verbinden gleich, anders als `id`.
    var uid: String { string(kAudioDevicePropertyDeviceUID) }
    var name: String { string(kAudioObjectPropertyName) }

    func read<T: Numeric>(
        _ initial: T, _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope
    ) -> T? {
        var address = Self.address(selector, scope)
        guard AudioObjectHasProperty(id, &address) else { return nil }
        var value = initial
        var size = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    func write<T: Numeric>(
        _ value: T, _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope
    ) {
        var address = Self.address(selector, scope)
        var settable = DarwinBoolean(false)
        guard AudioObjectHasProperty(id, &address),
              AudioObjectIsPropertySettable(id, &address, &settable) == noErr,
              settable.boolValue
        else { return }
        var value = value
        AudioObjectSetPropertyData(id, &address, 0, nil, UInt32(MemoryLayout<T>.size), &value)
    }

    private func string(_ selector: AudioObjectPropertySelector) -> String {
        var address = Self.address(selector, kAudioObjectPropertyScopeGlobal)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return "" }
        return value?.takeRetainedValue() as String? ?? ""
    }

    private static func systemDevice(_ selector: AudioObjectPropertySelector) -> AudioDevice? {
        let system = AudioDevice(id: AudioObjectID(kAudioObjectSystemObject))
        guard let id = system.read(AudioObjectID(0), selector, kAudioObjectPropertyScopeGlobal),
              id != kAudioObjectUnknown
        else { return nil }
        return AudioDevice(id: id)
    }

    private static func address(
        _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
}
