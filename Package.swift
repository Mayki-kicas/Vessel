// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ContainerUI",
    platforms: [
        .macOS("26.0")
    ],
    products: [
        .executable(name: "ContainerUI", targets: ["ContainerUI"])
    ],
    targets: [
        .executableTarget(
            name: "ContainerUI",
            path: "Sources/ContainerUI",
            swiftSettings: [
                // Le code fait beaucoup de shell-out via Foundation.Process ;
                // le mode langage v5 évite de se battre avec Sendable pour un MVP.
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
