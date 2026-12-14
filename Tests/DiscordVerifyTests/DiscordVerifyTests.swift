import Crypto
import Foundation
import Testing

@testable import DiscordVerify

/// Helpers for signing like Discord does: `signature(timestamp + body)`.
struct TestSigner {
    let privateKey = Curve25519.Signing.PrivateKey()

    var publicKeyHex: String { hex(privateKey.publicKey.rawRepresentation) }

    func signatureHex(timestamp: String, body: [UInt8]) throws -> String {
        let message = Array(timestamp.utf8) + body
        return hex(try privateKey.signature(for: message))
    }

    private func hex(_ data: some Sequence<UInt8>) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }
}

@Suite("DiscordVerifier")
struct DiscordVerifierTests {
    let signer = TestSigner()
    let timestamp = "1700000000"
    let body = Array(#"{"type":1}"#.utf8)

    func makeVerifier() throws -> DiscordVerifier {
        try DiscordVerifier(publicKeyHex: signer.publicKeyHex)
    }

    @Test func validSignaturePasses() throws {
        let signature = try signer.signatureHex(
            timestamp: timestamp,
            body: body
        )
        #expect(
            try makeVerifier().isValid(
                signatureHex: signature,
                timestamp: timestamp,
                body: body
            )
        )
    }

    @Test func uppercaseHexSignaturePasses() throws {
        let signature = try signer.signatureHex(
            timestamp: timestamp,
            body: body
        ).uppercased()
        #expect(
            try makeVerifier().isValid(
                signatureHex: signature,
                timestamp: timestamp,
                body: body
            )
        )
    }

    @Test func emptyBodyCanBeVerified() throws {
        let signature = try signer.signatureHex(timestamp: timestamp, body: [])
        #expect(
            try makeVerifier().isValid(
                signatureHex: signature,
                timestamp: timestamp,
                body: [UInt8]()
            )
        )
    }

    @Test func tamperedBodyFails() throws {
        let signature = try signer.signatureHex(
            timestamp: timestamp,
            body: body
        )
        let tampered = Array(#"{"type":2}"#.utf8)
        #expect(
            try !makeVerifier().isValid(
                signatureHex: signature,
                timestamp: timestamp,
                body: tampered
            )
        )
    }

    @Test func tamperedTimestampFails() throws {
        let signature = try signer.signatureHex(
            timestamp: timestamp,
            body: body
        )
        #expect(
            try !makeVerifier().isValid(
                signatureHex: signature,
                timestamp: "1700000001",
                body: body
            )
        )
    }

    @Test func wrongKeyFails() throws {
        let signature = try signer.signatureHex(
            timestamp: timestamp,
            body: body
        )
        let other = try DiscordVerifier(publicKeyHex: TestSigner().publicKeyHex)
        #expect(
            !other.isValid(
                signatureHex: signature,
                timestamp: timestamp,
                body: body
            )
        )
    }

    @Test(arguments: [
        "",
        "zz",
        "abc",  // odd length
        "00",  // too short
        String(repeating: "0", count: 128),  // right length, not a valid signature
        String(repeating: "0", count: 130),  // too long
        String(repeating: "g", count: 128),  // right length, not hex
        "é",
    ])
    func malformedSignatureReturnsFalse(signature: String) throws {
        #expect(
            try !makeVerifier().isValid(
                signatureHex: signature,
                timestamp: timestamp,
                body: body
            )
        )
    }

    @Test func emptyTimestampReturnsFalse() throws {
        let signature = try signer.signatureHex(timestamp: "", body: body)
        #expect(
            try !makeVerifier().isValid(
                signatureHex: signature,
                timestamp: "",
                body: body
            )
        )
    }

    @Test func allEmptyReturnsFalse() throws {
        #expect(
            try !makeVerifier().isValid(
                signatureHex: "",
                timestamp: "",
                body: [UInt8]()
            )
        )
    }

    @Test func invalidPublicKeysThrow() {
        #expect(throws: DiscordVerifierError.invalidPublicKeyHex) {
            try DiscordVerifier(publicKeyHex: "not a hex")
        }
        #expect(throws: DiscordVerifierError.invalidPublicKeyLength(1)) {
            try DiscordVerifier(publicKeyHex: "00")
        }
        #expect(throws: DiscordVerifierError.invalidPublicKeyLength(0)) {
            try DiscordVerifier(publicKeyHex: "")
        }
    }
}

@Suite("Hex")
struct HexTests {
    @Test func decodesMixedCase() {
        #expect(Hex.decode("00ff10Ab") == [0x00, 0xFF, 0x10, 0xAB])
    }

    @Test func decodesEmpty() {
        #expect(Hex.decode("") == [])
    }

    @Test(arguments: ["a", "abc", "0x", "gg"])
    func rejectsInvalid(input: String) {
        #expect(Hex.decode(input) == nil)
    }
}
