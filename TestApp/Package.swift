// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TranslatorTest",
    platforms: [.macOS("26.0")],
    targets: [
        .executableTarget(name: "TranslatorTest", path: "Sources/TranslatorTest")
    ],
    swiftLanguageModes: [.v5]
)
