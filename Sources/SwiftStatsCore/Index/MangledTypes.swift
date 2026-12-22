//
//  MangledTypes.swift
//  SwiftStatsCore
//
//  How a member's USR begins when its type has an Objective-C USR (issue
//  111). `class Panel: NSObject` in `Lib` is `c:@M@Lib@objc(cs)Panel`, but
//  its members that aren't `@objc` have Swift USRs, which begin with what
//  Swift mangles the type as (`s:3Lib5PanelC`), in every extension and
//  target too. The compiler gives an Objective-C USR only to a type at
//  file scope, so that is the module's name, the type's, and a letter for
//  its kind. Names are mangled as the compiler's `ManglingUtils.h` does:
//  a word an earlier name, or the same one, already holds is a letter
//  (`CoreThing` in `Core` is `0A5Thing`), and a name that isn't a plain
//  ASCII identifier is in Punycode.
//

/// What Swift mangles types with Objective-C USRs as.
enum MangledTypes {
    /// The words a mangled name can refer back to.
    private typealias Words = [Substring.UTF8View]

    /// How the Objective-C USR of a type in a Swift module begins.
    private static let typePrefix = "c:@M@"
    /// How the USR of an `@objc` member an extension declares begins.
    private static let extensionPrefix = "c:@CM@"
    /// What follows the module in a type's USR, and the letter Swift
    /// mangles that kind of type with: a class or actor, an enum, and a
    /// protocol.
    private static let kinds = [("@objc(cs)", "C"), ("@E@", "O"), ("@objc(pl)", "P")]
    /// The most words a mangled name can refer back to, a letter each.
    private static let wordLimit = 26

    /// How the Swift USRs of the members of the type named `typePath`
    /// begin, its own USR `usr` an Objective-C one: one for a plain name,
    /// two for a name in backticks, which the compiler keeps only when the
    /// name needs them; none for another USR.
    static func memberPrefixes(ofType usr: String, typePath: String) -> [String] {
        guard usr.hasPrefix(typePrefix) else {
            return []
        }
        let rest = usr.dropFirst(typePrefix.count)
        guard let end = rest.firstIndex(of: "@"),
              let kind = kinds.first(where: { rest[end...].hasPrefix($0.0) }) else {
            return []
        }
        let module = String(rest[..<end])
        let inner = String(typePath.dropFirst().dropLast())
        let names = typePath == "`\(inner)`" ? [inner, typePath] : [typePath]
        return names.map { "s:" + nominal(module: module, name: $0) + kind.1 }
    }

    /// The USR of the type an extension extends, by the USR `usr` of an
    /// `@objc` member it declares: `c:@CM@App@Lib@objc(cs)Panel(im)poke` in
    /// a target `App`, `c:@CM@Lib@objc(cs)Panel(im)poke` in the type's own.
    /// Nil for a type no Swift module declares (`c:@CM@App@@objc(cs)NSObject`)
    /// and for another USR.
    static func extendedType(ofMember usr: String) -> String? {
        guard isExtensionMember(usr), let kind = usr.firstRange(of: "@objc("), let end = usr.lastIndex(of: "(") else {
            return nil
        }
        let modules = usr[..<kind.lowerBound].dropFirst(extensionPrefix.count)
            .split(separator: "@", omittingEmptySubsequences: false)
        guard let module = modules.last, module.isEmpty == false, kind.lowerBound < end else {
            return nil
        }
        return typePrefix + module + usr[kind.lowerBound..<end]
    }

    /// Whether `usr` is one of an `@objc` member an extension declares.
    static func isExtensionMember(_ usr: String) -> Bool {
        usr.hasPrefix(extensionPrefix)
    }

    /// The module `name` as it is mangled at the start of a name.
    static func module(_ name: String) -> String {
        var words: Words = []
        return identifier(name, words: &words)
    }

    /// The type `name` of `module`, mangled without its kind.
    private static func nominal(module: String, name: String) -> String {
        var words: Words = []
        let context = identifier(module, words: &words)
        // A name that repeats the module's refers back to it whole.
        return context + (name.utf8.elementsEqual(module.utf8) ? "AA" : identifier(name, words: &words))
    }

    /// `name` mangled as an identifier after names holding `words`, its own
    /// new words added to them.
    private static func identifier(_ name: String, words: inout Words) -> String {
        guard isPlain(name) else {
            let encoded = Punycode.encoded(name)
            let first = encoded.utf8.first ?? 0
            let separator = isDigit(first) || first == UInt8(ascii: "_") ? "_" : ""
            return "00\(encoded.utf8.count)\(separator)\(encoded)"
        }
        var repeated: [(range: Range<String.Index>, word: Int)] = []
        for range in wordRanges(name) {
            let word = name[range].utf8
            if let known = words.firstIndex(where: { $0.elementsEqual(word) }) {
                repeated.append((range, known))
            } else if word.count > 1, words.count < wordLimit {
                words.append(word)
            }
        }
        var mangled = repeated.isEmpty ? "" : "0"
        var position = name.startIndex
        for (index, found) in repeated.enumerated() {
            mangled += literal(name[position..<found.range.lowerBound])
            // The last one is a capital.
            let base = index == repeated.count - 1 ? UInt8(ascii: "A") : UInt8(ascii: "a")
            mangled.unicodeScalars.append(Unicode.Scalar(base + UInt8(found.word)))
            position = found.range.upperBound
        }
        let rest = literal(name[position...])
        return mangled + (rest.isEmpty ? "0" : rest)
    }

    /// `text` after its length; nothing when it is empty.
    private static func literal(_ text: Substring) -> String {
        text.isEmpty ? "" : "\(text.utf8.count)\(text)"
    }

    /// Whether `name` is mangled as it is: ASCII letters, digits, `_` and
    /// `$`, no digit first.
    private static func isPlain(_ name: String) -> Bool {
        guard let first = name.utf8.first, isDigit(first) == false else {
            return false
        }
        return name.unicodeScalars.allSatisfy(Punycode.isPlain)
    }

    /// The words of the plain `name`: each begins at a character that is
    /// no digit or `_`, and ends before a `_` or before a capital that
    /// follows something else.
    private static func wordRanges(_ name: String) -> [Range<String.Index>] {
        let bytes = name.utf8
        var ranges: [Range<String.Index>] = []
        var start: String.Index?
        var previous: UInt8 = 0
        for index in bytes.indices {
            let byte = bytes[index]
            if let begun = start, byte == UInt8(ascii: "_") || isCapital(byte) && isCapital(previous) == false {
                ranges.append(begun..<index)
                start = nil
            }
            if start == nil, isDigit(byte) == false, byte != UInt8(ascii: "_") {
                start = index
            }
            previous = byte
        }
        return ranges + (start.map { [$0..<name.endIndex] } ?? [])
    }

    /// Whether `byte` is an ASCII digit.
    private static func isDigit(_ byte: UInt8) -> Bool {
        (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte)
    }

    /// Whether `byte` is an ASCII capital.
    private static func isCapital(_ byte: UInt8) -> Bool {
        (UInt8(ascii: "A")...UInt8(ascii: "Z")).contains(byte)
    }
}
