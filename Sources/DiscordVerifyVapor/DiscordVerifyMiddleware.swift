import DiscordVerify
import Vapor

/// Vapor middleware that rejects requests without a valid Discord signature.
///
/// Missing headers or an invalid signature result in `401 Unauthorized`, and a body larger than
/// `maxBodySize` in `413 Payload Too Large`. Verified PING interactions are answered with a PONG
/// unless `respondToPing` is `false`.
public struct DiscordVerifyMiddleware: AsyncMiddleware {
    /// Header carrying the hex-encoded Ed25519 signature.
    static let signatureHeader = "X-Signature-Ed25519"
    /// Header carrying the signed timestamp.
    static let timestampHeader = "X-Signature-Timestamp"

    private let verifier: DiscordVerifier
    private let maxBodySize: Int
    private let respondToPing: Bool

    /// Creates the middleware from a verifier.
    ///
    /// - Parameters:
    ///   - verifier: The verifier used to check signatures.
    ///   - maxBodySize: Maximum request body size in bytes. Defaults to 1 MiB.
    ///   - respondToPing: Whether to answer PING interactions automatically.
    public init(
        verifier: DiscordVerifier,
        maxBodySize: Int = 1024 * 1024,
        respondToPing: Bool = true
    ) {
        self.verifier = verifier
        self.maxBodySize = maxBodySize
        self.respondToPing = respondToPing
    }

    /// Creates the middleware from the application’s hex public key.
    ///
    /// - Parameters:
    ///   - publicKey: The public key from the Discord Developer Portal.
    ///   - maxBodySize: Maximum request body size in bytes. Defaults to 1 MiB.
    ///   - respondToPing: Whether to answer PING interactions automatically.
    /// - Throws: ``DiscordVerifierError`` if the public key is invalid.
    public init(
        publicKey: String,
        maxBodySize: Int = 1024 * 1024,
        respondToPing: Bool = true
    ) throws {
        self.init(
            verifier: try DiscordVerifier(publicKeyHex: publicKey),
            maxBodySize: maxBodySize,
            respondToPing: respondToPing
        )
    }

    public func respond(to request: Request, chainingTo next: AsyncResponder)
        async throws -> Response
    {
        guard let signature = request.headers.first(name: Self.signatureHeader),
            let timestamp = request.headers.first(name: Self.timestampHeader)
        else {
            throw Abort(.unauthorized)
        }

        // Collecting stores the buffer on the request, so the route can still read it.
        let buffer =
            try await request.body.collect(max: maxBodySize).get()
            ?? ByteBuffer()

        guard
            verifier.isValid(
                signatureHex: signature,
                timestamp: timestamp,
                body: buffer.readableBytesView
            )
        else {
            throw Abort(.unauthorized)
        }

        if respondToPing, Self.isPing(buffer) {
            var headers = HTTPHeaders()
            headers.contentType = .json
            return Response(
                status: .ok,
                headers: headers,
                body: .init(string: #"{"type":1}"#)
            )
        }

        return try await next.respond(to: request)
    }

    /// Only called after the signature has been verified.
    private static func isPing(_ buffer: ByteBuffer) -> Bool {
        struct Probe: Decodable { let type: Int }
        guard let probe = try? JSONDecoder().decode(Probe.self, from: buffer)
        else { return false }
        return probe.type == 1
    }
}
