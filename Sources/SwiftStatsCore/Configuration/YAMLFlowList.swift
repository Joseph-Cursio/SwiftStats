//
//  YAMLFlowList.swift
//  SwiftStatsCore
//
//  A list of texts as one line of YAML flow, the way the history
//  collector records its list-valued options (PRD §6.2, §10.1): `[]`, or
//  each item quoted between `[` and `]`, separated by `, `. An item is
//  single-quoted, its quotes doubled, when every scalar in it is one
//  libyaml counts printable (no line break, tab or control); any other
//  item is double-quoted, with the backslash, the quote, the tab and every
//  other unprintable scalar escaped. Every item is quoted, so no text
//  reads as a separator, a number or null: two different lists never
//  give the same line, and the line, pasted as the key's value in
//  `.swiftstats.yml`, reads back as the same list (but for a leading byte
//  order mark, which the configuration drops as it reads the file, so no
//  configured item starts with one).
//

/// One-line YAML flow sequences of quoted texts.
enum YAMLFlowList {
    /// The scalars that break a line in YAML or as Unicode: line feed,
    /// carriage return, next line, line separator, paragraph separator.
    private static let lineBreaks: Set<Unicode.Scalar> = ["\n", "\r", "\u{85}", "\u{2028}", "\u{2029}"]
    /// The printable ASCII scalars (space to tilde).
    private static let printableASCII: ClosedRange<UInt32> = 0x20...0x7E
    /// Printable scalars from no-break space to the last before the surrogates.
    private static let printableLow: ClosedRange<UInt32> = 0xA0...0xD7FF
    /// Printable scalars after the surrogates, up to U+FFFD.
    private static let printableHigh: ClosedRange<UInt32> = 0xE000...0xFFFD
    /// The byte order mark, which libyaml doesn't count printable.
    private static let byteOrderMark: UInt32 = 0xFEFF
    /// The first scalar a `\u` escape can't hold.
    private static let firstAstral: UInt32 = 0x1_0000
    /// The radix an escape is written in.
    private static let hexadecimal = 16
    /// The digits of a `\u` escape.
    private static let shortEscapeDigits = 4
    /// The digits of a `\U` escape.
    private static let longEscapeDigits = 8

    /// `items` as a flow sequence, such as `['a | b', 'it''s']`.
    static func text(_ items: [String]) -> String {
        "[" + items.map(quoted).joined(separator: ", ") + "]"
    }

    /// `item` single-quoted when it can be, double-quoted otherwise.
    private static func quoted(_ item: String) -> String {
        guard item.unicodeScalars.allSatisfy(isPrintable) else {
            return doubleQuoted(item)
        }
        return "'" + item.replacingOccurrences(of: "'", with: "''") + "'"
    }

    /// Whether libyaml counts `scalar` printable, line breaks and the tab aside.
    private static func isPrintable(_ scalar: Unicode.Scalar) -> Bool {
        let value = scalar.value
        return printableASCII.contains(value)
            || (printableLow.contains(value) && lineBreaks.contains(scalar) == false)
            || (printableHigh.contains(value) && value != byteOrderMark)
            || value >= firstAstral
    }

    /// `item` between double quotes, escaped.
    private static func doubleQuoted(_ item: String) -> String {
        let escaped = item.unicodeScalars.map { scalar -> String in
            switch scalar {
            case "\\":
                return "\\\\"

            case "\"":
                return "\\\""

            case "\t":
                return "\\t"

            default:
                return isPrintable(scalar) ? String(scalar) : escape(scalar)
            }
        }
        return "\"" + escaped.joined() + "\""
    }

    /// `scalar` as a `\u` or `\U` escape.
    private static func escape(_ scalar: Unicode.Scalar) -> String {
        let digits = String(scalar.value, radix: hexadecimal, uppercase: true)
        let (prefix, width) = scalar.value < firstAstral ? ("\\u", shortEscapeDigits) : ("\\U", longEscapeDigits)
        return prefix + String(repeating: "0", count: width - digits.count) + digits
    }
}
