// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Nova",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(name: "Nova", targets: ["Nova"])
    ],
    targets: [
        .executableTarget(
            name: "Nova",
            path: "Sources/Nova",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("Speech"),
                .linkedFramework("ApplicationServices")
            ]
        )
    ]
)
