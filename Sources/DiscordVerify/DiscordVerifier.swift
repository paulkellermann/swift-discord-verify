import Crypto

/// Errors thrown when creating a ``DiscordVerifier``.
public enum DiscordVerifierError: Error, Equatable, Sendable {
    /// The public key is not valid hexadecimal.
    case invalidPublicKeyHex
    /// The public key does not decode to exactly 32 bytes.
    case invalidPublicKeyLength(Int)
    /// The bytes are not a valid Ed25519 public key.
    case invalidPublicKey
}

/// Verifies the Ed25519 signatures Discord attaches to interaction requests.
///
/// - SeeAlso:
/// [Configuring an Interactions Endpoint URL](https://docs.discord.com/developers/interactions/overview#configuring-an-interactions-endpoint-url)
public struct DiscordVerifier: Sendable {
    private static let publicKeyLength = 32
    private static let signatureLength = 64

    private let publicKey: Curve25519.Signing.PublicKey

    /// Creates a verifier from the application’s public key.
    ///
    /// - Parameter publicKeyHex: The 64-character hex public key shown in the Discord Developer Portal.
    /// - Throws: ``DiscordVerifierError`` if the key is not valid.
    public init(publicKeyHex: String) throws {
        guard let bytes = Hex.decode(publicKeyHex) else {
            throw DiscordVerifierError.invalidPublicKeyHex
        }
        guard bytes.count == Self.publicKeyLength else {
            throw DiscordVerifierError.invalidPublicKeyLength(bytes.count)
        }
        do {
            self.publicKey = try Curve25519.Signing.PublicKey(
                rawRepresentation: bytes
            )
        } catch {
            throw DiscordVerifierError.invalidPublicKey
        }
    }

    /// Checks a request signature.
    ///
    /// Malformed input returns `false`. This method never throws.
    ///
    /// - Parameters:
    ///   - signatureHex: The value of the `X-Signature-Ed25519` header.
    ///   - timestamp: The value of the `X-Signature-Timestamp` header.
    ///   - body: The raw request body.
    /// - Returns: `true` only if the signature is valid for `timestamp + body`.
    public func isValid<Body: Sequence<UInt8>>(
        signatureHex: String,
        timestamp: String,
        body: Body
    ) -> Bool {
        guard let signature = Hex.decode(signatureHex),
            signature.count == Self.signatureLength,
            !timestamp.isEmpty
        else {
            return false
        }

        var message = [UInt8](timestamp.utf8)
        message.append(contentsOf: body)
        return publicKey.isValidSignature(signature, for: message)
    }
}
