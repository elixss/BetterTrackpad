// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "BetterTrackpad",
    platforms: [.macOS(.v14)],
    targets: [
        // Reine Gestenlogik ohne Systemzugriff, damit sie sich testen lässt.
        .target(name: "GestureCore"),
        // C-Layout der Touch-Daten aus dem privaten MultitouchSupport-Framework.
        .target(name: "CMultitouch"),
        .executableTarget(
            name: "BetterTrackpad",
            dependencies: ["GestureCore", "CMultitouch"],
            // Übersetzt nur das Xcode-Projekt, das auch die App baut.
            exclude: ["Localizable.xcstrings"]
        ),
        .testTarget(name: "GestureCoreTests", dependencies: ["GestureCore", "CMultitouch"]),
    ],
    swiftLanguageVersions: [.v5]
)
