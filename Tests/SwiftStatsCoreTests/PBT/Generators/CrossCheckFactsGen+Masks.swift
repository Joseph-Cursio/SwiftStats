//
//  CrossCheckFactsGen+Masks.swift
//  SwiftStatsCoreTests
//
//  The reference classes `CrossCheckFactsGen` draws its `typeEdge` rows'
//  masks from (M7b, design §5.2, §9.4): each class is the bits one kind of
//  reference gives, its type-mention, site, member and `implicit` bits.
//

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
}
