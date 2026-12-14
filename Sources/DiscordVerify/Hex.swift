enum Hex {
    /// Decodes a hex string into bytes.
    ///
    /// - Returns: The decoded bytes, or `nil` if the string has an odd length
    ///   or contains a non-hex character. An empty string decodes to `[]`.
    static func decode(_ string: String) -> [UInt8]? {
        let utf8 = Array(string.utf8)
        guard utf8.count.isMultiple(of: 2) else { return nil }

        var bytes: [UInt8] = []
        bytes.reserveCapacity(utf8.count / 2)

        var index = 0
        while index < utf8.count {
            guard let high = nibble(utf8[index]),
                let low = nibble(utf8[index + 1])
            else {
                return nil
            }
            bytes.append(high << 4 | low)
            index += 2
        }
        return bytes
    }

    private static func nibble(_ ascii: UInt8) -> UInt8? {
        switch ascii {
        case UInt8(ascii: "0")...UInt8(ascii: "9"): ascii - UInt8(ascii: "0")
        case UInt8(ascii: "a")...UInt8(ascii: "f"):
            ascii - UInt8(ascii: "a") + 10
        case UInt8(ascii: "A")...UInt8(ascii: "F"):
            ascii - UInt8(ascii: "A") + 10
        default: nil
        }
    }
}
