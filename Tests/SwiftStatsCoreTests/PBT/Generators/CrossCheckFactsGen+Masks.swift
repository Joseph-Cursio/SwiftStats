//
//  CrossCheckFactsGen+Masks.swift
//  SwiftStatsCoreTests
//
//  The reference classes `CrossCheckFactsGen` draws its `typeEdge` rows'
//  masks from (M7b, design §5.2, §9.4): each class is the bits one kind of
//  reference gives, its type-mention, site, member and `implicit` bits. A
//  real row's mask is the OR over all its references, so a second class is
//  sometimes OR-ed in, into the row or its twin alone when it has one, so
//  that two rows' masks merge too; half of these mixes put an enum case beside a
//  plain mention, which rule 22 must leave unclassified, or a signature
//  beside a qualifier, which is rule 15's and not rule 14's. And a row is
//  sometimes in the referenced type's target and another. Each label counts
//  a mix only when an item shows it.
//

import PropertyBased
@testable import SwiftStatsCore

extension CrossCheckFactsGen {
    /// A `typeEdge` row's reference class: its type-mention, site and
    /// member bits.
    enum MaskClass: String, CaseIterable, Sendable {
        /// A type mention as an attribute's name and in an extension's
        /// head.
        case attributeExtensionHead
        /// A type mention only as an attribute's name, with `implicit` and
        /// `member`, as a property wrapper's.
        case attributeMember
        /// A type mention only as an attribute's name.
        case attributeName
        /// A type mention as an attribute's name and at a plain site.
        case attributePlain
        /// A type mention as an attribute's name and as a qualifier.
        case attributeQualifier
        /// A type mention as an attribute's name and in a signature.
        case attributeSignature
        /// No reference-class bit.
        case bare
        /// A type mention only in an extension's head.
        case extensionHead
        /// `implicit` and `member`.
        case implicitMember
        /// Only `implicit`.
        case implicitOnly
        /// Only `member`.
        case member
        /// Only `memberCase`.
        case memberCase
        /// A type mention at a signature site and a plain one.
        case mixedSites
        /// A type mention at a plain site.
        case plain
        /// A type mention only as a qualifier.
        case qualifier
        /// A qualifier mention with a member.
        case qualifierMember
        /// A type mention only in a signature.
        case signature

        /// The class's bits.
        var mask: TypeEdgeMask {
            switch self {
            case .attributeExtensionHead:
                [.typeMention, .siteExtensionHead, .siteAttributeName]
            case .attributeMember:
                [.implicit, .typeMention, .member, .siteAttributeName]
            case .attributeName:
                [.typeMention, .siteAttributeName]
            case .attributePlain:
                [.typeMention, .sitePlain, .siteAttributeName]
            case .attributeQualifier:
                [.typeMention, .siteQualifier, .siteAttributeName]
            case .attributeSignature:
                [.typeMention, .siteSignature, .siteAttributeName]
            case .implicitOnly:
                [.implicit]
            case .implicitMember:
                [.implicit, .member]
            case .member:
                [.member]
            case .memberCase:
                [.memberCase]
            case .mixedSites:
                [.typeMention, .siteSignature, .sitePlain]
            case .bare:
                []
            case .plain:
                [.typeMention, .sitePlain]
            case .qualifier:
                [.typeMention, .siteQualifier]
            case .qualifierMember:
                [.typeMention, .siteQualifier, .member]
            case .signature:
                [.typeMention, .siteSignature]
            case .extensionHead:
                [.typeMention, .siteExtensionHead]
            }
        }
    }

    /// Which classes a row's mask mixes.
    enum MixForm: Sendable {
        /// The row's own and any other.
        case anyTwo
        /// A plain mention and an enum case of the type.
        case caseBesideMention
        /// A qualifier and a mention in a signature.
        case signatureBesideQualifier
    }

    /// What a row's mask holds beside its own class's bits.
    struct MaskMix: Sendable {
        /// Nothing.
        static let plain = Self(own: nil, extra: nil, bothTargets: false)

        /// The row's own class instead of the drawn one, if the mix says
        /// which.
        let own: MaskClass?
        /// The class whose bits are OR-ed in, if any.
        let extra: MaskClass?
        /// Whether the row is in the referenced type's target and in
        /// another one.
        let bothTargets: Bool
    }

    /// The label of an unclassified edge whose pair names the type at a
    /// plain site and through an enum case, and through no other member.
    static let caseBesideMention = "`typeMention` OR-ed with `memberCase`"
    /// The label of a `signatureExpression` edge whose pair names the type
    /// in a signature and as a qualifier; a qualifier beside an extension's
    /// head alone, which is that kind too, doesn't count.
    static let signatureBesideQualifier = "a qualifier OR-ed with a signature site"
    /// The label of an index-only referrer with a row in the referenced
    /// type's target and another.
    static let bothTargets = "a row in both targets"
    /// The label of an index-only edge whose rows' masks differ.
    static let twoMasks = "rows of two masks merged"
    /// The label of an `extensionPlacement` edge with a reference at home and
    /// its plain mentions abroad.
    static let plainAbroad = "a plain mention abroad beside a reference at home"
    /// The label of an unclassified edge with plain mentions at home and
    /// abroad.
    static let plainInBoth = "a plain mention at home and one abroad"
    /// Every label of this file.
    static let maskLabels = [
        caseBesideMention, signatureBesideQualifier, bothTargets, twoMasks, plainAbroad, plainInBoth
    ]

    /// How often a second class is OR-ed into a row's.
    static let extraClassRate: Float = 0.25
    /// The forms a mix takes, `anyTwo` as often as the others together.
    static let mixForms: [MixForm] = [.anyTwo, .anyTwo, .caseBesideMention, .signatureBesideQualifier]
    /// Where the plain mention of a row in its owner's target and a third one
    /// can be: abroad, at home, or in both.
    static let plainPlaces = 3
    /// How often a row is in the referenced type's target and another.
    static let bothTargetsRate: Float = 0.1

    /// A row's drawn mix.
    static let maskMix = zip(
        Gen.bool(extraClassRate),
        Pick.element(of: mixForms),
        Pick.element(of: MaskClass.allCases),
        Gen.bool(bothTargetsRate)
    )
    .map { mixed, form, extra, both in
        guard mixed else {
            return MaskMix(own: nil, extra: nil, bothTargets: both)
        }
        return switch form {
        case .anyTwo:
            MaskMix(own: nil, extra: extra, bothTargets: both)
        case .caseBesideMention:
            MaskMix(own: .plain, extra: .memberCase, bothTargets: both)
        case .signatureBesideQualifier:
            MaskMix(own: .qualifier, extra: .signature, bothTargets: both)
        }
    }

    /// `mask`, its plain mention where the row of `draw` can have it: abroad
    /// when all its references are, and otherwise at home, abroad or both.
    static func placed(_ mask: TypeEdgeMask, of draw: RowDraw) -> TypeEdgeMask {
        guard draw.foreignTarget, mask.contains(.sitePlain) else {
            return mask
        }
        let abroad = mask.subtracting(.sitePlain).union(.siteForeignPlain)
        guard draw.ownerTarget else {
            return abroad
        }
        return switch (draw.source + draw.target) % plainPlaces {
        case 0:
            abroad

        case 1:
            mask

        default:
            abroad.union(mask)
        }
    }

    /// The labels of an edge `item` with a plain mention abroad.
    private static func foreignLabels(of item: CrossCheckReference.Item, mask: Int) -> Set<String> {
        typealias Mask = CrossCheckReference.Mask
        guard mask & Mask.siteForeignPlain != 0 else {
            return []
        }
        if item.kind == .extensionPlacement, mask & Mask.ownerTarget != 0 {
            return [plainAbroad]
        }
        return item.kind == .unclassified && mask & Mask.sitePlain != 0 ? [plainInBoth] : []
    }

    /// The mask labels `facts` reach, given the reference's `items`.
    static func maskLabels(
        of facts: CrossCheckReference.Facts,
        items: [CrossCheckReference.Item]
    ) -> Set<String> {
        typealias Mask = CrossCheckReference.Mask
        var edges: [[String]: Set<Int>] = [:]
        var split: Set<[String]> = []
        for row in facts.typeEdges {
            let source = row.source?.parts ?? [row.container ?? ""]
            if row.mask & Mask.edge != 0 {
                edges[source + row.target.parts, default: []].insert(row.mask)
            }
            if row.mask & Mask.sameTarget != 0, row.mask & Mask.otherTarget != 0 {
                split.insert(row.target.parts + source)
            }
        }
        var labels: Set<String> = []
        for item in items where item.side == .index {
            if item.family == .referrers, split.contains(item.key) {
                labels.insert(bothTargets)
            }
            guard item.family == .edges, let masks = edges[item.key] else {
                continue
            }
            let mask = masks.reduce(0, |)
            if masks.count > 1 {
                labels.insert(twoMasks)
            }
            if item.kind == .unclassified, mask & Mask.typeMention != 0, mask & Mask.memberCase != 0,
               mask & Mask.member == 0 {
                labels.insert(caseBesideMention)
            }
            labels.formUnion(foreignLabels(of: item, mask: mask))
            if item.kind == .signatureExpression, mask & Mask.siteQualifier != 0, mask & Mask.siteSignature != 0 {
                labels.insert(signatureBesideQualifier)
            }
        }
        return labels
    }
}
