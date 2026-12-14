# Swift Discord Verify

Ed25519 signature verification for custom [Discord interaction endpoints](https://docs.discord.com/developers/interactions/overview#configuring-an-interactions-endpoint-url), with a [Vapor](https://github.com/vapor/vapor) middleware.

Discord signs `timestamp + body` using Ed25519 and sends the hex-encoded signature in `X-Signature-Ed25519` and the timestamp in `X-Signature-Timestamp` headers in each interaction.

## Installation

```swift
dependencies: [
    .package(url: "https://github.com/paulkellermann/swift-discord-verify.git", from: "0.1.0"),
],
targets: [
    .target(name: "MyApp", dependencies: [
        .product(name: "DiscordVerifyVapor", package: "swift-discord-verify"),
        // or standalone, without Vapor:
        // .product(name: "DiscordVerify", package: "swift-discord-verify"),
    ]),
]
```

## Usage

### Vapor

```swift
import DiscordVerifyVapor
import Vapor

func routes(_ app: Application) throws {
    guard let publicKey = Environment.get("DISCORD_PUBLIC_KEY") else {
        fatalError("DISCORD_PUBLIC_KEY is not set")
    }
    let discord = app.grouped(try DiscordVerifyMiddleware(publicKey: publicKey))

    discord.post("interactions") { req async throws -> Response in
        // The signature is verified and PING requests are already answered.

        let interaction = try req.content.decode(MyInteraction.self)
        // ...
    }
}
```

Missing headers or an invalid signature result in `401 Unauthorized`. Verified PING requests are answered automatically (disable it by passing `respondToPing: false`). Bodies larger than `maxBodySize` (default 1 MiB) are rejected with `413 Payload Too Large`.

### Standalone

```swift
import DiscordVerify

let verifier = try DiscordVerifier(publicKeyHex: publicKey)
let isValid = verifier.isValid(
    signatureHex: signatureHeader,   // X-Signature-Ed25519
    timestamp: timestampHeader,      // X-Signature-Timestamp
    body: rawBodyBytes
)
```

`isValid` returns `false` for malformed input and never throws.
