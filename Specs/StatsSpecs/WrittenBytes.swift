import Foundation

/// Bytes a feature can't hold, since a feature is UTF-8: it writes the byte
/// 0xE9 as `<0xE9>`.
enum WrittenBytes {
    /// The base of a written byte's digits.
    private static let hexadecimal = 16

    /// The bytes `text` stands for.
    static func data(of text: String) -> Data {
        var data = Data()
        var rest = text[...]
        while let written = rest.firstMatch(of: /<0x([0-9A-Fa-f]{2})>/) {
            data += Data(rest[..<written.range.lowerBound].utf8)
            data += UInt8(written.1, radix: hexadecimal).map { [$0] } ?? []
            rest = rest[written.range.upperBound...]
        }
        return data + Data(rest.utf8)
    }
}
