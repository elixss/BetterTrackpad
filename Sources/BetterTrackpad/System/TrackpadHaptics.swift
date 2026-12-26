import AppKit

enum HapticStrength: Int32 {
    // Feste Stufen des Trackpads. Die öffentliche Schnittstelle kennt keine Stärke
    // und fühlt sich schwächer an als `medium`.
    case medium = 4
    case strong = 6
}

/// Klicks über den Motor des Trackpads. Fehlt die private Schnittstelle oder lehnt
/// sie ab, übernimmt die öffentliche.
@MainActor
final class TrackpadHaptics {
    private typealias DeviceID = @convention(c) (UnsafeMutableRawPointer, UnsafeMutablePointer<UInt64>) -> Int32
    private typealias Create = @convention(c) (UInt64) -> Unmanaged<CFTypeRef>?
    private typealias Open = @convention(c) (CFTypeRef) -> Int32
    private typealias Actuate = @convention(c) (CFTypeRef, Int32, UInt32, Float, Float) -> Int32

    private let library: DynamicLibrary
    private var actuators: [UnsafeMutableRawPointer: CFTypeRef] = [:]

    init(library: DynamicLibrary) {
        self.library = library
    }

    func open(_ device: UnsafeMutableRawPointer) {
        guard let readID = library.symbol("MTDeviceGetDeviceID", as: DeviceID.self),
              let create = library.symbol("MTActuatorCreateFromDeviceID", as: Create.self),
              let open = library.symbol("MTActuatorOpen", as: Open.self)
        else { return }
        var id: UInt64 = 0
        guard readID(device, &id) == 0, let actuator = create(id)?.takeRetainedValue(),
              open(actuator) == 0
        else { return }
        actuators[device] = actuator
    }

    func closeAll() {
        if let close = library.symbol("MTActuatorClose", as: Open.self) {
            for actuator in actuators.values { _ = close(actuator) }
        }
        actuators = [:]
    }

    func click(_ strength: HapticStrength, on device: UnsafeMutableRawPointer?) {
        if let device, let actuator = actuators[device],
           let actuate = library.symbol("MTActuatorActuate", as: Actuate.self),
           actuate(actuator, strength.rawValue, 0, 0, 0) == 0 {
            return
        }
        NSHapticFeedbackManager.defaultPerformer.perform(
            strength == .strong ? .generic : .levelChange, performanceTime: .now)
    }
}
