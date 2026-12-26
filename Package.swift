// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "BetterTrackpad",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.11.1"),
    ],
    targets: [
        // Reine Gestenlogik ohne Systemzugriff, damit sie sich testen lässt.
        .target(name: "GestureCore"),
        // C-Layout der Touch-Daten aus dem privaten MultitouchSupport-Framework.
        .target(name: "CMultitouch"),
        .executableTarget(
            name: "BetterTrackpad",
            dependencies: ["GestureCore", "CMultitouch", .product(name: "Sparkle", package: "Sparkle")],
            // Übersetzt nur das Xcode-Projekt, das auch die App baut.
            exclude: ["Localizable.xcstrings"]
        ),
        .testTarget(name: "GestureCoreTests", dependencies: ["GestureCore", "CMultitouch"]),
    ],
    swiftLanguageVersions: [.v5]
)
