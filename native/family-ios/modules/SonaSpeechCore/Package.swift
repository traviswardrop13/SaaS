// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SonaSpeechCore",
    platforms: [.iOS(.v15), .macOS(.v13)],
    products: [.library(name: "SonaSpeechCore", targets: ["SonaSpeechCore"])],
    targets: [
        // Objective-C only because Swift cannot catch the exceptions Apple's
        // audio engine raises.
        .target(name: "SonaAudioGuard"),
        .target(name: "SonaSpeechCore", dependencies: [.target(name: "SonaAudioGuard", condition: .when(platforms: [.iOS]))],
                resources: [.copy("Resources/PracticeSyllableTables.json")]),
        .testTarget(name: "SonaSpeechCoreTests", dependencies: ["SonaSpeechCore"], resources: [.copy("Fixtures")])
    ]
)
