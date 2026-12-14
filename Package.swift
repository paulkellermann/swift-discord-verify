// swift-tools-version:6.0

import PackageDescription

let package = Package(
    name: "swift-discord-verify",
    platforms: [
        .macOS(.v13),
    ],
    products: [
        .library(name: "DiscordVerify", targets: ["DiscordVerify"]),
        .library(name: "DiscordVerifyVapor", targets: ["DiscordVerifyVapor"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-crypto.git", "3.0.0"..<"5.0.0"),
        .package(url: "https://github.com/vapor/vapor.git", from: "4.110.1"),
    ],
    targets: [
        .target(
            name: "DiscordVerify",
            dependencies: [
                .product(name: "Crypto", package: "swift-crypto"),
            ]
        ),
        .target(
            name: "DiscordVerifyVapor",
            dependencies: [
                "DiscordVerify",
                .product(name: "Vapor", package: "vapor"),
            ]
        ),
        .testTarget(
            name: "DiscordVerifyTests",
            dependencies: [
                "DiscordVerify",
                .product(name: "Crypto", package: "swift-crypto"),
            ]
        ),
        .testTarget(
            name: "DiscordVerifyVaporTests",
            dependencies: [
                "DiscordVerifyVapor",
                .product(name: "Crypto", package: "swift-crypto"),
                .product(name: "VaporTesting", package: "vapor"),
            ]
        ),
    ]
)
