//
//  ConfigCase.swift
//  SwiftStatsCoreTests
//
//  One input of P11.1: a valid configuration, perhaps with one flaw put
//  in, laid out as text; or text that isn't a configuration at all. A
//  valid one drawn from the generator's valid branch holds keys given
//  null (PRD §10.1: each reads exactly as if it were missing), and then
//  the text without those keys too; it may also hold a key written after
//  a tag (PRD §10.1, U21: a key is read by its text, whatever its tag),
//  and then the text without the tag too.
//

import Testing

/// A configuration's text, and how it was made.
struct ConfigCase: Sendable, CustomTestStringConvertible {
    /// The valid configuration's members, before any flaw.
    let members: [YAMLDraft.Member]
    /// The flaw put in, or nil.
    let flaw: ConfigFlaw?
    /// Text that isn't a configuration, which replaces the members, or nil.
    let soup: String?
    /// How the members are laid out.
    let layout: ConfigLayout
    /// The paths of the keys `members` give null, none a prefix of
    /// another; empty for none.
    let nulled: [[String]]
    /// The path of the key `members` write after a tag; empty for none.
    let tagged: [String]

    /// Whether the text is the valid configuration, unflawed.
    var isValid: Bool {
        flaw == nil && soup == nil
    }

    /// The text read.
    var text: String {
        soup ?? layout.text(of: flaw.map { $0.applied(to: members) } ?? members)
    }

    /// The text of a valid configuration holding keys given null, with
    /// those keys removed; nil for any other text.
    var unsetText: String? {
        guard isValid, nulled.isEmpty == false else {
            return nil
        }
        let unset = nulled.reduce(members) { kept, path in YAMLDraft.removing(at: path, in: kept) }
        return layout.text(of: unset)
    }

    /// The text of a valid configuration holding a tagged key, with the
    /// key written without its tag; nil for any other text.
    var untaggedText: String? {
        guard isValid, tagged.isEmpty == false else {
            return nil
        }
        return layout.text(of: YAMLDraft.untagging(at: tagged, in: members))
    }

    /// The text as a Swift literal, and its flaw, in ASCII, so a
    /// failure's seed reaches the console.
    var testDescription: String {
        let made = soup != nil ? "not a configuration" : flaw.map { "flaw: \($0)" } ?? "valid"
        let nulls = nulled.map { $0.joined(separator: ".") }.joined(separator: ", ")
        let null = nulled.isEmpty ? "" : ", \(nulls) given null"
        let tag = tagged.isEmpty ? "" : ", \(tagged.joined(separator: ".")) tagged"
        return PBTTrace.ascii("YAML \(text.debugDescription) (\(made)\(null)\(tag))")
    }
}
