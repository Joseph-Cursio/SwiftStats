//
//  DiagnosticText.swift
//  SwiftStatsCore
//
//  A diagnostic's whole message split from its suffixes (M7, design §6.1):
//  ` [<id>]`, which `-debug-diagnostic-names` appends, then ` [#<Group>]`
//  for a grouped diagnostic (`[shared_mutable_state_decl]
//  [#MutableGlobalVariable]`), the group's name after the names of the
//  groups it is in when it has any (`[#RegionIsolation::
//  SendingRisksDataRace]`, in one piece; issue 137), read from the end of
//  the joined text, on Unicode scalars: a Prepend scalar just before a
//  suffix's ` [` joins the space into one Character, but it ends the
//  message and the suffix is still read (design B23, decided U13), as the
//  checker reads code points.
//

/// A message, its diagnostic ID and its group.
struct DiagnosticText: Hashable, Sendable {
    /// The scalars a diagnostic ID is made of.
    private static let identifierScalars = Set("abcdefghijklmnopqrstuvwxyz0123456789_".unicodeScalars)
    /// What opens a group's suffix.
    private static let groupOpening = " [#".unicodeScalars
    /// What opens an ID's suffix.
    private static let identifierOpening = " [".unicodeScalars
    /// What stands between the names of a group's suffix.
    private static let groupSeparator = "::".unicodeScalars
    /// What closes a suffix.
    private static let closing: Unicode.Scalar = "]"

    /// The message without its suffixes or trailing white space.
    let message: String
    /// The diagnostic ID; nil when none ends the text.
    let identifier: String?
    /// The group as printed, the groups it is in included
    /// (`RegionIsolation::SendingRisksDataRace`); nil when none ends the
    /// text.
    let group: String?

    /// Whether the text ends with an ID or a group: a message can end
    /// there (it may still go on, when the suffix was a quoted source
    /// line's).
    var isComplete: Bool {
        identifier != nil || group != nil
    }

    /// `text` split: a trailing ` [#<names>]` is the group, one name of
    /// letters and digits or several joined by `::`, and a trailing
    /// ` [<lowercase letters, digits and _>]` before it the ID.
    init(_ text: String) {
        var rest = Substring(text).unicodeScalars
        while rest.last?.properties.isWhitespace == true {
            rest.removeLast()
        }
        var foundGroup: String?
        if let name = Self.suffix(of: rest, opening: Self.groupOpening),
           name.split(separator: Self.groupSeparator, omittingEmptySubsequences: false).allSatisfy(Self.isGroupName) {
            foundGroup = String(Substring(name))
            rest = rest[..<name.startIndex].dropLast(Self.groupOpening.count)
        }
        var foundIdentifier: String?
        if let name = Self.suffix(of: rest, opening: Self.identifierOpening),
           name.allSatisfy(Self.identifierScalars.contains) {
            foundIdentifier = String(Substring(name))
            rest = rest[..<name.startIndex].dropLast(Self.identifierOpening.count)
        }
        message = String(Substring(rest))
        identifier = foundIdentifier
        group = foundGroup
    }

    /// Whether `name` is one group's name: ASCII letters and digits, at
    /// least one.
    private static func isGroupName(_ name: Substring.UnicodeScalarView) -> Bool {
        !name.isEmpty && name.allSatisfy { scalar in
            scalar.isASCII && (scalar.properties.isAlphabetic || scalar.properties.numericType != nil)
        }
    }

    /// The non-empty scalars between the last `opening` of `text` and the
    /// `]` that ends it; nil when it doesn't end so.
    private static func suffix(
        of text: Substring.UnicodeScalarView,
        opening: String.UnicodeScalarView
    ) -> Substring.UnicodeScalarView? {
        guard text.last == closing, let start = text.ranges(of: opening).last else {
            return nil
        }
        let name = text[start.upperBound..<text.index(before: text.endIndex)]
        return name.isEmpty ? nil : name
    }
}
