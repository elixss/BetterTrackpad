import CoreGraphics

/// Helligkeit des eingebauten Displays über das private DisplayServices-Framework.
enum BrightnessController {
    private typealias Get = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private static let library = DynamicLibrary(
        "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices")
    private static let getBrightness = library.symbol("DisplayServicesGetBrightness", as: Get.self)
    private static let setBrightness = library.symbol("DisplayServicesSetBrightness", as: Set.self)

    static var brightness: Double? {
        get {
            guard let display = builtInDisplay, let getBrightness else { return nil }
            var value: Float = 0
            return getBrightness(display, &value) == 0 ? Double(value) : nil
        }
        set {
            guard let newValue, let display = builtInDisplay else { return }
            _ = setBrightness?(display, Float(newValue))
        }
    }

    private static var builtInDisplay: CGDirectDisplayID? {
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(16, &displays, &count) == .success else { return nil }
        return displays.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
    }
}
