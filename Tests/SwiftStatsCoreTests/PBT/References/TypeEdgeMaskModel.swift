//
//  TypeEdgeMaskModel.swift
//  SwiftStatsCoreTests
//
//  The `typeEdge` rows and masks as design §5.1 and §5.2 word them
//  (M7b, design §9.4, `TypeEdgeMaskPBT.maskMatchesModel`, T11), over the
//  same occurrences the product reads (`ReferenceGraph.Input`), written
//  here apart from `ReferenceCounting`: each reference's container comes
//  from the product's resolver (M7's, tested on its own) and a type
//  mention's site from the product's classifier (§5.3, which the
//  checker's probe covers), but which references count, their referrer
//  and every bit are decided here, nesting by type paths, which are
//  plain here, rather than the index's parents. A row is a (referenced USR, referrer) pair:
//  `0|<usr>` for an owner, `1|<description>` for a container with none.
//

@testable import SwiftStatsCore

/// The rows and masks §5.1 and §5.2 give.
enum TypeEdgeMaskModel {
    /// One row's key: the referenced USR and the referrer.
    struct Pair: Hashable, Sendable, CustomStringConvertible {
        /// The referenced type's USR.
        let referenced: String
        /// `0|<owner USR>` or `1|<container description>`.
        let referrer: String

        /// The pair, readable.
        var description: String {
            "\(referrer) -> \(referenced)"
        }
    }

    /// A counted reference: the row it counts for, and its bits there.
    struct Reference {
        /// The reference.
        let located: OccurrenceFacts.Located
        /// The row's key.
        let pair: Pair
        /// The bits.
        let bits: TypeEdgeMask
    }

    /// Whether `first` and `second` are ancestor and descendant, either
    /// way: one module and file scope, one path a dotted prefix of the
    /// other's.
    static func nested(_ first: TypeIdentity, _ second: TypeIdentity) -> Bool {
        guard first.module == second.module, first.typeFile == second.typeFile else {
            return false
        }
        return first.typePath.hasPrefix(second.typePath + ".") || second.typePath.hasPrefix(first.typePath + ".")
    }

    /// The rows of `input`'s references and their masks.
    static func masks(_ input: ReferenceGraph.Input) -> [Pair: TypeEdgeMask] {
        references(input).reduce(into: [:]) { masks, reference in
            masks[reference.pair, default: []].formUnion(reference.bits)
        }
    }

    /// `input`'s references that count, in order.
    static func references(_ input: ReferenceGraph.Input) -> [Reference] {
        let resolver = ReferenceResolver(input)
        let types = input.ownership.types
        let ownership = input.ownership
        var sites = ReferenceSite.Classifier(parsed: input.parsed, occurrences: input.join.filedOccurrences) { found in
            ReferenceCounting.namesPackageType(found, in: ownership)
        }
        var counted: [Reference] = []
        for located in input.facts.references {
            let occurrence = located.occurrence
            let container = resolver.container(of: located)
            if let target = container.target, input.testModules.contains(target) {
                continue
            }
            let referenced = types[occurrence.usr] == nil ? input.ownership.owner(of: occurrence.usr) : occurrence.usr
            guard let referenced, let type = types[referenced], type.isProduction, container.owner != referenced else {
                continue
            }
            var bits: TypeEdgeMask = container.target == type.module ? .sameTarget : .otherTarget
            let referrer: String
            if let owner = container.owner, let ownerType = types[owner] {
                referrer = "0|\(owner)"
                bits.insert(container.target == ownerType.module ? .ownerTarget : .foreignTarget)
                if nested(ownerType.identity, type.identity) {
                    bits.insert(.nested)
                } else if ownerType.isProduction {
                    bits.insert(.edge)
                }
            } else if let owner = container.owner {
                referrer = "0|\(owner)"
            } else {
                referrer = "1|\(container.identity.description)"
            }
            if occurrence.roles & IndexSymbolKind.Role.implicit != 0 {
                bits.insert(.implicit)
            } else if occurrence.usr == referenced {
                bits.insert(.typeMention)
                let site = sites.site(of: located)?.bit(isForeign: false) ?? .sitePlain
                // Design erratum E17: a plain mention abroad has a bit of its own.
                bits.insert(site == .sitePlain && bits.contains(.foreignTarget) ? .siteForeignPlain : site)
            } else if occurrence.kind == IndexSymbolKind.enumConstant {
                bits.insert(.memberCase)
            } else {
                bits.insert(.member)
            }
            let pair = Pair(referenced: referenced.text, referrer: referrer)
            counted.append(Reference(located: located, pair: pair, bits: bits))
        }
        return counted
    }

    /// The product's rows of `edges`, keyed as the model keys them.
    static func rows(_ edges: TypeEdges) -> [Pair: TypeEdgeMask] {
        var rows: [Pair: TypeEdgeMask] = [:]
        for row in edges.rows {
            let referrer = switch row.from {
            case let .owner(usr, _):
                "0|\(usr)"

            case .container(let description):
                "1|\(description)"
            }
            rows[Pair(referenced: row.toUsr, referrer: referrer)] = row.mask
        }
        return rows
    }
}
