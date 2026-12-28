//
//  TypeEdgeMask.swift
//  SwiftStatsCore
//
//  What a `typeEdge` row's references were (M7b, design §5.2): the OR,
//  over every counted reference of one referrer to one production type,
//  of its placement bits (whether the pair is one of M7's type edges, the
//  container's target against the referenced type's and, for an owner
//  referrer, against the owner's, and whether owner and referenced type
//  are nested), its reference class (implicit; a type mention, with its
//  site class from SwiftStats' parse, `ReferenceSite`; an enum case
//  member; another member). Bits 6, 7 and 18 onwards are reserved: a
//  stored mask holding one is damaged. Bits are named, in bit order, as
//  the scan JSON spells a mask, so the site class bits 16 (added for issue
//  40) and 17 (issue 174) come last.
//

/// The reference classes, site classes and placement bits of one referrer
/// pair's references, OR-ed.
struct TypeEdgeMask: OptionSet, Hashable, Sendable {
    /// The pair is one of M7's type edges: a production owner, the two
    /// not nested.
    static let edge = Self(rawValue: 1 << 0)
    /// The container's target is the referenced type's module.
    static let sameTarget = Self(rawValue: 1 << 1)
    /// It isn't.
    static let otherTarget = Self(rawValue: 1 << 2)
    /// For an owner referrer: the container's target is the owner type's
    /// module.
    static let ownerTarget = Self(rawValue: 1 << 3)
    /// For an owner referrer: it isn't (an extension of the owner declared
    /// in another target).
    static let foreignTarget = Self(rawValue: 1 << 4)
    /// Owner and referenced type are ancestor and descendant, either way;
    /// such a pair is never an edge.
    static let nested = Self(rawValue: 1 << 5)
    /// An occurrence with the implicit role.
    static let implicit = Self(rawValue: 1 << 8)
    /// A non-implicit occurrence of the referenced type itself.
    static let typeMention = Self(rawValue: 1 << 9)
    /// A type mention qualifying a nested type (`A` in `A.B`).
    static let siteQualifier = Self(rawValue: 1 << 10)
    /// A type mention in a parameter's default value or an attribute's
    /// arguments.
    static let siteSignature = Self(rawValue: 1 << 11)
    /// A type mention among an extension's extended type's generic
    /// arguments, or in its `where` clause.
    static let siteExtensionHead = Self(rawValue: 1 << 12)
    /// A type mention at any other site, but for `siteForeignPlain`'s.
    static let sitePlain = Self(rawValue: 1 << 13)
    /// A non-implicit occurrence of a member of the type whose symbol is
    /// an enum case.
    static let memberCase = Self(rawValue: 1 << 14)
    /// A non-implicit occurrence of any other member of the type.
    static let member = Self(rawValue: 1 << 15)
    /// A type mention in an attribute's name (`@Lines`), its generic
    /// arguments included.
    static let siteAttributeName = Self(rawValue: 1 << 16)
    /// For an owner referrer: a type mention at any other site, in an
    /// extension of the owner declared in another target.
    static let siteForeignPlain = Self(rawValue: 1 << 17)

    /// Every bit with its name, in bit order.
    static let named: [(bit: Self, name: String)] = [
        (.edge, "edge"),
        (.sameTarget, "sameTarget"),
        (.otherTarget, "otherTarget"),
        (.ownerTarget, "ownerTarget"),
        (.foreignTarget, "foreignTarget"),
        (.nested, "nested"),
        (.implicit, "implicit"),
        (.typeMention, "typeMention"),
        (.siteQualifier, "siteQualifier"),
        (.siteSignature, "siteSignature"),
        (.siteExtensionHead, "siteExtensionHead"),
        (.sitePlain, "sitePlain"),
        (.memberCase, "memberCase"),
        (.member, "member"),
        (.siteAttributeName, "siteAttributeName"),
        (.siteForeignPlain, "siteForeignPlain")
    ]
    /// Every defined bit.
    static let defined = Self(named.map(\.bit))
    /// The six site classes.
    static let sites: Self = [
        .siteQualifier, .siteSignature, .siteExtensionHead, .sitePlain, .siteAttributeName, .siteForeignPlain
    ]

    /// The bits, raw.
    let rawValue: Int

    /// The set bits' names, in bit order.
    var names: [String] {
        Self.named.filter { contains($0.bit) }.map(\.name)
    }

    /// Whether a reserved bit (6, 7, 18 onwards, or a negative value's
    /// sign) is set.
    var hasReservedBits: Bool {
        rawValue & ~Self.defined.rawValue != 0
    }

    /// A mask of the bits `rawValue`.
    init(rawValue: Int) {
        self.rawValue = rawValue
    }

    /// The mask whose bits are named `names`, as `names` spells them; nil
    /// when a name is none of `named`'s.
    init?(names: [String]) {
        var bits: Self = []
        for name in names {
            guard let bit = Self.named.first(where: { $0.name == name })?.bit else {
                return nil
            }
            bits.formUnion(bit)
        }
        self = bits
    }
}
