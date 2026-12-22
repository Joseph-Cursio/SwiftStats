//
//  Punycode.swift
//  SwiftStatsCore
//
//  A name in the Punycode Swift mangles it in (RFC 3492): the basic
//  characters, `_` when there are any, then the others' places as numbers
//  in base 36, whose digits are `a` to `z` and `A` to `J`. An ASCII
//  character no plain name holds, such as the backticks and spaces of a
//  raw identifier, isn't basic: a space stands as a no-break one, and any
//  other moved up by 0xD800, as the compiler has them.
//

/// Swift's Punycode.
enum Punycode {
    // RFC 3492's parameters (section 5).
    private static let base = 36
    private static let minimum = 1
    private static let maximum = 26
    private static let skew = 38
    private static let damp = 700
    private static let firstBias = 72
    private static let firstCode = 0x80
    private static let half = 2

    /// What the compiler adds to an ASCII character no plain name holds.
    private static let moved = 0xD800
    /// What a space of a raw identifier stands as.
    private static let noBreakSpace = 0xA0

    /// Whether a plain name can hold `scalar`: an ASCII letter or digit,
    /// `_` or `$`.
    static func isPlain(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar {
        case "A"..."Z", "a"..."z", "0"..."9", "_", "$":
            true

        default:
            false
        }
    }

    /// `name` in Punycode.
    static func encoded(_ name: String) -> String {
        let codes = name.unicodeScalars.map(code)
        var output = String(String.UnicodeScalarView(name.unicodeScalars.filter(isPlain)))
        let basic = output.utf8.count
        if basic > 0 {
            output += "_"
        }
        var handled = basic
        var code = firstCode
        var delta = 0
        var bias = firstBias
        while handled < codes.count, let next = codes.filter({ $0 >= code }).min() {
            delta += (next - code) * (handled + 1)
            code = next
            for other in codes {
                if other < code {
                    delta += 1
                } else if other == code {
                    output += digits(delta, bias: bias)
                    bias = adapted(delta, count: handled + 1, isFirst: handled == basic)
                    delta = 0
                    handled += 1
                }
            }
            delta += 1
            code += 1
        }
        return output
    }

    /// The code `scalar` is written by.
    private static func code(_ scalar: Unicode.Scalar) -> Int {
        let value = Int(scalar.value)
        if scalar.isASCII == false || isPlain(scalar) {
            return value
        }
        return scalar == " " ? noBreakSpace : value + moved
    }

    /// `delta` as a number of variable length (RFC 3492, section 3.3).
    private static func digits(_ delta: Int, bias: Int) -> String {
        var text = ""
        var rest = delta
        var place = base
        while true {
            let threshold = min(max(place - bias, minimum), maximum)
            if rest < threshold {
                return text + digit(rest)
            }
            text += digit(threshold + (rest - threshold) % (base - threshold))
            rest = (rest - threshold) / (base - threshold)
            place += base
        }
    }

    /// The digit for `value`: `a` to `z`, then `A` to `J`.
    private static func digit(_ value: Int) -> String {
        let letters = 26
        let first = value < letters ? UInt8(ascii: "a") : UInt8(ascii: "A")
        return String(Unicode.Scalar(first + UInt8(value % letters)))
    }

    /// The bias after `delta`, the `count`th character's (section 6.1).
    private static func adapted(_ delta: Int, count: Int, isFirst: Bool) -> Int {
        var rest = isFirst ? delta / damp : delta / half
        rest += rest / count
        var bias = 0
        while rest > (base - minimum) * maximum / half {
            rest /= base - minimum
            bias += base
        }
        return bias + (base - minimum + 1) * rest / (rest + skew)
    }
}
