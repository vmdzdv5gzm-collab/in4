// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "in4",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "in4", targets: ["in4"])
    ],
    targets: [
        .executableTarget(
            name: "in4",
            path: "Sources/in4",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("IOKit"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreWLAN"),
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("UserNotifications"),
                .linkedFramework("SystemConfiguration")
            ]
        )
    ]
)
