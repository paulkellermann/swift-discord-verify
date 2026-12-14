import Crypto
import DiscordVerifyVapor
import Foundation
import Testing
import VaporTesting

@Suite("DiscordVerifyMiddleware")
struct DiscordVerifyMiddlewareTests {
    let privateKey = Curve25519.Signing.PrivateKey()
    let timestamp = "1700000000"

    var publicKeyHex: String { hex(privateKey.publicKey.rawRepresentation) }

    func hex(_ bytes: some Sequence<UInt8>) -> String {
        bytes.map { String(format: "%02x", $0) }.joined()
    }

    func sign(_ body: [UInt8], timestamp: String? = nil) throws -> String {
        hex(
            try privateKey.signature(
                for: Array((timestamp ?? self.timestamp).utf8) + body
            )
        )
    }

    /// Runs `test` against an app with `POST /interactions` behind the middleware.
    /// The route echoes the body it can read, so tests can check it is still available.
    func withApp(
        maxBodySize: Int = 1024 * 1024,
        respondToPing: Bool = true,
        _ test: (Application) async throws -> Void
    ) async throws {
        let app = try await Application.make(.testing)
        do {
            let middleware = try DiscordVerifyMiddleware(
                publicKey: publicKeyHex,
                maxBodySize: maxBodySize,
                respondToPing: respondToPing
            )
            app.grouped(middleware).post("interactions") {
                req async throws -> String in
                req.body.string ?? ""
            }
            try await test(app)
        } catch {
            try? await app.asyncShutdown()
            throw error
        }
        try await app.asyncShutdown()
    }

    func headers(signature: String, timestamp: String? = nil) -> HTTPHeaders {
        [
            "X-Signature-Ed25519": signature,
            "X-Signature-Timestamp": timestamp ?? self.timestamp,
        ]
    }

    @Test func validRequestPassesThroughWithBodyReadable() async throws {
        let body = #"{"type":2,"data":{"name":"hi"}}"#
        let signature = try sign(Array(body.utf8))
        try await withApp { app in
            try await app.testing().test(
                .POST,
                "interactions",
                headers: headers(signature: signature),
                body: ByteBuffer(string: body)
            ) { res async in
                #expect(res.status == .ok)
                #expect(res.body.string == body)
            }
        }
    }

    @Test func missingHeadersReturn401() async throws {
        let body = "{}"
        let signature = try sign(Array(body.utf8))
        try await withApp { app in
            // No headers
            try await app.testing().test(
                .POST,
                "interactions",
                body: ByteBuffer(string: body)
            ) { res async in
                #expect(res.status == .unauthorized)
            }
            // Signature only
            try await app.testing().test(
                .POST,
                "interactions",
                headers: ["X-Signature-Ed25519": signature],
                body: ByteBuffer(string: body)
            ) { res async in
                #expect(res.status == .unauthorized)
            }
            // Timestamp only
            try await app.testing().test(
                .POST,
                "interactions",
                headers: ["X-Signature-Timestamp": timestamp],
                body: ByteBuffer(string: body)
            ) { res async in
                #expect(res.status == .unauthorized)
            }
        }
    }

    @Test func badSignatureReturns401() async throws {
        let body = #"{"type":2}"#
        let signature = try sign(Array(body.utf8))
        try await withApp { app in
            // Tampered body
            try await app.testing().test(
                .POST,
                "interactions",
                headers: headers(signature: signature),
                body: ByteBuffer(string: #"{"type":3}"#)
            ) { res async in
                #expect(res.status == .unauthorized)
            }
            // Tampered timestamp
            try await app.testing().test(
                .POST,
                "interactions",
                headers: headers(signature: signature, timestamp: "1700000001"),
                body: ByteBuffer(string: body)
            ) { res async in
                #expect(res.status == .unauthorized)
            }
            // Bad signature
            try await app.testing().test(
                .POST,
                "interactions",
                headers: headers(signature: "not-hex"),
                body: ByteBuffer(string: body)
            ) { res async in
                #expect(res.status == .unauthorized)
            }
        }
    }

    @Test func pingReturnsPong() async throws {
        let body = #"{"type":1}"#
        let signature = try sign(Array(body.utf8))
        try await withApp { app in
            try await app.testing().test(
                .POST,
                "interactions",
                headers: headers(signature: signature),
                body: ByteBuffer(string: body)
            ) { res async in
                #expect(res.status == .ok)
                #expect(res.headers.contentType == .json)
                #expect(res.body.string == #"{"type":1}"#)
            }
        }
    }

    @Test func pingReachesRouteWhenAutoPongDisabled() async throws {
        // The route echoes the body, to distinguishe it from the built-in PONG.
        let body = #"{"type":1,"id":"abc"}"#
        let signature = try sign(Array(body.utf8))
        try await withApp(respondToPing: false) { app in
            try await app.testing().test(
                .POST,
                "interactions",
                headers: headers(signature: signature),
                body: ByteBuffer(string: body)
            ) { res async in
                #expect(res.status == .ok)
                #expect(res.body.string == body)
            }
        }
    }

    @Test func unsignedPingDoesNotGetPong() async throws {
        try await withApp { app in
            try await app.testing().test(
                .POST,
                "interactions",
                headers: headers(signature: String(repeating: "0", count: 128)),
                body: ByteBuffer(string: #"{"type":1}"#)
            ) { res async in
                #expect(res.status == .unauthorized)
            }
        }
    }

    @Test func largerBodyStillVerifies() async throws {
        // 256 KiB of JSON
        let padding = String(repeating: "x", count: 256 * 1024)
        let body = #"{"type":2,"data":{"padding":"\#(padding)"}}"#
        let signature = try sign(Array(body.utf8))
        try await withApp { app in
            try await app.testing().test(
                .POST,
                "interactions",
                headers: headers(signature: signature),
                body: ByteBuffer(string: body)
            ) { res async in
                #expect(res.status == .ok)
                #expect(res.body.string == body)
            }
        }
    }

    @Test func streamedBodyOverRealServerStillVerifies() async throws {
        // Over a live HTTP server the body arrives in multiple chunks.
        let padding = String(repeating: "y", count: 512 * 1024)
        let body = #"{"type":2,"data":{"padding":"\#(padding)"}}"#
        let signature = try sign(Array(body.utf8))
        try await withApp { app in
            try await app.testing(method: .running(port: 0)).test(
                .POST,
                "interactions",
                headers: headers(signature: signature),
                body: ByteBuffer(string: body)
            ) { res async in
                #expect(res.status == .ok)
                #expect(res.body.string == body)
            }
        }
    }

    @Test func bodyOverLimitIsRejected() async throws {
        let body = String(repeating: "z", count: 2048)
        let signature = try sign(Array(body.utf8))
        try await withApp(maxBodySize: 1024) { app in
            try await app.testing(method: .running(port: 0)).test(
                .POST,
                "interactions",
                headers: headers(signature: signature),
                body: ByteBuffer(string: body)
            ) { res async in
                #expect(res.status == .payloadTooLarge)
            }
        }
    }

    @Test func invalidPublicKeyThrowsOnInit() {
        #expect(throws: (any Error).self) {
            try DiscordVerifyMiddleware(publicKey: "nope")
        }
    }
}
