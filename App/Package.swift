// swift-tools-version: 6.0
import PackageDescription

var targets: [Target] = [
    .target(name: "TranslatorCore"),
    .testTarget(name: "TranslatorCoreTests", dependencies: ["TranslatorCore"]),
]
#if os(macOS)
targets.append(.executableTarget(name: "Translator", dependencies: ["TranslatorCore"]))
#endif

let package = Package(
    name: "Translator",
    platforms: [.macOS("26.0")],
    targets: targets,
    swiftLanguageModes: [.v5]
)
