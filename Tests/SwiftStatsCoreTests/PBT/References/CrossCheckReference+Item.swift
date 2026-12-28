//
//  CrossCheckReference+Item.swift
//  SwiftStatsCoreTests
//
//  One item as the reference gives it, and the mask bits it reads (design
//  §5.2's table, written out again here).
//

/// An item and the mask bits.
extension CrossCheckReference {
    /// One difference: its family, side, kind and key. The key spells:
    /// - `modulePairs`: [from, to];
    /// - `moduleValues`: [module, value name];
    /// - `edges`: the source's `Key.parts`, then the target's;
    /// - `referrers`: the referenced type's `Key.parts`, then the owner's
    ///   `Key.parts` or the container's description;
    /// - `cycles`: each member's `Key.parts`, members in code-point order
    ///   of their parts;
    /// - `testModules`: [module].
    struct Item: Hashable, Sendable {
        /// Its family.
        let family: Family
        /// Its side; nil for a module value.
        let side: Side?
        /// Its kind.
        let kind: Kind
        /// Its key.
        let key: [String]
    }

    /// Design §5.2's bits.
    enum Mask {
        /// Bit 0: one of M7's type edges.
        static let edge = 1
        /// Bit 1: the container's target is the referenced type's module.
        static let sameTarget = 1 << 1
        /// Bit 2: it isn't.
        static let otherTarget = 1 << 2
        /// Bit 3: the container's target is the owner's module.
        static let ownerTarget = 1 << 3
        /// Bit 4: it isn't.
        static let foreignTarget = 1 << 4
        /// Bit 5: owner and referenced type are ancestor and descendant.
        static let nested = 1 << 5
        /// Bit 8: an implicit occurrence.
        static let implicit = 1 << 8
        /// Bit 9: a non-implicit mention of the type itself.
        static let typeMention = 1 << 9
        /// Bit 10: a mention that qualifies a nested type.
        static let siteQualifier = 1 << 10
        /// Bit 11: a mention in a default value or an attribute's arguments.
        static let siteSignature = 1 << 11
        /// Bit 12: a mention in an extension's generic arguments or `where`.
        static let siteExtensionHead = 1 << 12
        /// Bit 13: a mention anywhere else, an attribute's name no longer
        /// among them (erratum E10).
        static let sitePlain = 1 << 13
        /// Bit 14: an enum case of the type.
        static let memberCase = 1 << 14
        /// Bit 15: any other member of the type.
        static let member = 1 << 15
        /// Bit 16: a mention in an attribute's name (erratum E10).
        static let siteAttributeName = 1 << 16
        /// Bit 17: a mention anywhere else, in an extension of the owner in
        /// another target (erratum E17).
        static let siteForeignPlain = 1 << 17
        /// The six site bits.
        static let sites = siteQualifier | siteSignature | siteExtensionHead | sitePlain | siteAttributeName
            | siteForeignPlain
        /// The four reference-class bits.
        static let referenceClasses = implicit | typeMention | memberCase | member
        /// Every defined bit by its name, in bit order; bits 6, 7 and 18
        /// onwards are reserved.
        static let named: [(name: String, bit: Int)] = [
            ("edge", edge), ("sameTarget", sameTarget), ("otherTarget", otherTarget), ("ownerTarget", ownerTarget),
            ("foreignTarget", foreignTarget), ("nested", nested), ("implicit", implicit),
            ("typeMention", typeMention), ("siteQualifier", siteQualifier), ("siteSignature", siteSignature),
            ("siteExtensionHead", siteExtensionHead), ("sitePlain", sitePlain), ("memberCase", memberCase),
            ("member", member), ("siteAttributeName", siteAttributeName),
            ("siteForeignPlain", siteForeignPlain)
        ]
    }
}
