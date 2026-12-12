//
//  SyntaxDraftModel+Edges.swift
//  SwiftStatsCoreTests
//
//  The syntax type edges and cycles a drafted package should store (M7b PBT
//  round 2, R2.2 `storedEdgesAreTheDraftsReferences`), written from the
//  words of the SwiftCodeMetrics Spec §2.2 (local types, extensions,
//  extension groups, nesting families, nested types), §2.4 (stored
//  properties), §7.3 (where type names are read, resolution, module
//  qualification, the superclass chain, outcome buckets), §9.4 (`ce`'s
//  names, edge kinds, exclusions, module-local edges), §9.5 and §10.3
//  (the graph and its components) and "Changes made during the v0.3
//  implementation" (its "Edge kinds", and its review rounds' coupling
//  kinds), and of the M7b design §1.3 (a merged type's kind and
//  inheritance come from its first declaration), §2.4 (kinds, credited
//  references, the first one with a position, function and declaration
//  references, cycles) and §3.3 (groups), over the draft's decisions and
//  the lines its rendering reports. Written apart from the
//  product's builder, joins and attribution, which its author did not
//  read. Endpoints are `types(of:)`'s keys. The credits are in
//  `+Credits`, the byte spans that decide a position in `+Spans`.
//
//  - **An edge** joins two of the model's types when a reference credits
//    it: a kept reference (from its source slot, or from the group an
//    extension of a slot invisible from its file forms), a local type's
//    member, a group's member. Its kinds are its credits' kinds: *exact*
//    when every credit's kind is decided, else a lower bound (presence
//    only for the undecided ones).
//  - **Kinds by form** (the slot's declared kind; the raw texts of §2.4):
//    `stored` gives `stored_property` from a struct, class or actor and
//    `case_payload` from an enum (Spec §9.4), and from a protocol, whose
//    member is a property requirement, `signature` (Spec, "Changes made
//    during the v0.3 implementation", first review round: "a protocol's
//    requirement signatures (parameter, result, `throws` and property
//    types) are `signature` references"); `signature` gives `signature`;
//    `body` gives `body`; `alias` gives `typealias` and its member's
//    `stored` kind (a protocol's typealias is at file scope, in no type,
//    so only its requirement credits, `signature`); `inherit` and
//    `conformance` (an extension's clause) give, whatever the entry's
//    place in its clause, `refinement` from a protocol to a protocol,
//    `conformance` from any other type to a protocol and `inheritance` to
//    any other target (Spec, the same section's "Edge kinds": "An
//    inheritance-clause name becomes `refinement` (protocol to protocol),
//    `conformance` (other type to protocol) or `inheritance` (any other
//    target)", and its third review round: "a protocol's class
//    constraint ... is an `inheritance` edge, not `refinement`"; these
//    widen §9.4's `inheritance` line, "superclass that resolves to a
//    module class", to a class's later entries and to non-class
//    sources); `extensionMember` is *unspecified* (a computed property's
//    type is neither a stored property nor named by §9.4's signature
//    list, and the property types the changes section names are a
//    protocol's requirements'); a local's member `stored_property` or
//    `signature`; a group's member `signature`. Where a slot's merged
//    kind (its first declaration's, `types(of:)`) differs from its
//    declared kind, its own declaration isn't the one SwiftCodeMetrics
//    reads first (§1.3: kind and inheritance come from it; §2.4's stored
//    property is in the "primary" member block), so kinds from that
//    declaration are *unspecified*, and `inherit` and `conformance` kinds
//    are given only when declared and merged kinds classify alike.
//  - **No edge** from a reference into another target (edges are
//    module-local, §9.4; the name resolves to no module type, §7.3), into
//    a slot whose `private` family is declared in another file than the
//    spelling (Spec §2.2's key holds that file; R2.2's card), inside one
//    nesting family (a local belongs to its host's, §2.2; §9.4's
//    exclusions), from a type to itself, or from the `Shadow`'s
//    `Swift.<Name>`, which module qualification sends to the platform
//    table (§7.3 step 1). A local's member credits the local only, not
//    its host: a nested type's body is excluded from the outer type's
//    metrics (Spec §2.2), read here as holding for local types too.
//  - **The first credited reference with a position** (§2.4): credits in
//    (file in code point order, line) order. A credit surely has a
//    position when its source's candidate ranges (its declarations and
//    the extensions folded into it, §2.4) in other files can't hold its
//    offset (`+Spans`); else, since §2.4's two kinds of reference treat it
//    differently and the cited sections don't say which list a spelling
//    is in, it *may* have none. The edge admits each credit's place up to
//    the first sure one, and no position when none is sure.
//  - **Cycles** are `ReachabilityModel`'s components of two or more over
//    the model's edges (§10.3: over all edges, whatever their kinds).
//

@testable import SwiftStatsCore

/// The edges and cycles the model gives.
extension SyntaxDraftModel {
    /// The kinds an edge should carry.
    struct EdgeKinds: Hashable, Sendable, CustomStringConvertible {
        /// The kinds the cited sections decide.
        let known: Set<String>
        /// Whether those are all of them; else they are a lower bound.
        let exact: Bool

        /// The kinds, readable.
        var description: String {
            "{\(known.sorted().joined(separator: ", "))}" + (exact ? "" : " at least")
        }

        /// Whether `kinds` meet these.
        func admits(_ kinds: Set<String>) -> Bool {
            exact ? kinds == known : kinds.isSuperset(of: known)
        }
    }

    /// Where a reference spells its target: a package-relative path and a
    /// line, from 1.
    struct Place: Hashable, Sendable, CustomStringConvertible {
        /// The file's package-relative path.
        let file: String
        /// The line.
        let line: Int

        /// The place, readable.
        var description: String {
            "\(file):\(line)"
        }

        /// Whether `file` and `line` are this place, the path compared by
        /// its Unicode scalars (an NFD path is not its NFC spelling).
        func isAt(file other: String, line otherLine: Int) -> Bool {
            file.unicodeScalars.elementsEqual(other.unicodeScalars) && line == otherLine
        }
    }

    /// The places an edge's first credited reference with a position may
    /// be at (§2.4's `file` and `line`).
    struct FirstReference: Hashable, Sendable, CustomStringConvertible {
        /// The places admitted, in (file in code point order, line) order,
        /// up to the first credit sure of a position.
        let admitted: [Place]
        /// Whether no position at all is admitted.
        let admitsNone: Bool

        /// Whether exactly one answer is admitted.
        var isSpecified: Bool {
            admitted.count + (admitsNone ? 1 : 0) == 1
        }

        /// The answers, readable.
        var description: String {
            (admitted.map(\.description) + (admitsNone ? ["none"] : [])).joined(separator: " or ")
        }

        /// Whether a stored `file` and `line` (both nil for none) are
        /// admitted.
        func admits(file: String?, line: Int?) -> Bool {
            guard let file, let line else {
                return admitsNone
            }
            return admitted.contains { $0.isAt(file: file, line: line) }
        }
    }

    /// One syntax type edge the scan should store.
    struct StoredEdge: Hashable, Sendable, CustomStringConvertible {
        /// The naming type.
        let source: Key
        /// The named type.
        let target: Key
        /// Its kinds.
        let kinds: EdgeKinds
        /// Its first credited reference with a position.
        let first: FirstReference

        /// The edge, readable.
        var description: String {
            "\(SyntaxDraftModel.describe(source)) -> \(SyntaxDraftModel.describe(target)) \(kinds) first \(first)"
        }

        /// Whether `lhs` is listed before `rhs`: by source, then target,
        /// as `StoredType.precedes` lists types.
        static func precedes(_ lhs: Self, _ rhs: Self) -> Bool {
            let left = listing(lhs.source) + listing(lhs.target)
            return left.lexicographicallyPrecedes(listing(rhs.source) + listing(rhs.target), by: codePointPrecedes)
        }
    }

    /// The pair of types an edge joins.
    private struct Ends: Hashable {
        /// The naming type.
        let source: Key
        /// The named type.
        let target: Key
    }

    /// Every syntax type edge `draft` should store, in
    /// `StoredEdge.precedes` order.
    static func edges(of draft: SyntaxModuleDraft) -> [StoredEdge] {
        let credited = Dictionary(grouping: EdgeReading(draft).credits()) { Ends(source: $0.source, target: $0.target) }
        return credited
            .map { ends, credits in
                let decided = credits.compactMap(\.kind)
                return StoredEdge(
                    source: ends.source,
                    target: ends.target,
                    kinds: EdgeKinds(known: Set(decided), exact: decided.count == credits.count),
                    first: firstReference(of: credits)
                )
            }
            .sorted(by: StoredEdge.precedes)
    }

    /// The syntax cycles `draft` should store: the components of two or
    /// more of its model edges, each a set of keys; no order.
    static func cycles(of draft: SyntaxModuleDraft) -> [Set<Key>] {
        cycles(over: edges(of: draft))
    }

    /// The components of two or more over `edges` (§10.3).
    static func cycles(over edges: [StoredEdge]) -> [Set<Key>] {
        ReachabilityModel.components(
            nodes: edges.flatMap { [$0.source, $0.target] },
            edges: edges.map { ($0.source, $0.target) }
        )
    }

    /// A key, readable: module, path, a group marked, a local's function.
    static func describe(_ key: Key) -> String {
        let group = key.kindClass == .extensionGroup ? " [group]" : ""
        return "\(key.module).\(key.typePath)\(group)" + (key.localTo.map { " in \($0)" } ?? "")
    }

    /// The places `credits`' first reference with a position may be at:
    /// each credit's in (file in code point order, line) order, up to the
    /// first that surely has a position; none too when no credit is sure.
    private static func firstReference(of credits: [Credit]) -> FirstReference {
        let ordered = credits.sorted { lhs, rhs in
            factPrecedes((lhs.place.file, lhs.place.line), (rhs.place.file, rhs.place.line))
        }
        var admitted: [Place] = []
        for credit in ordered {
            if admitted.contains(where: { $0.isAt(file: credit.place.file, line: credit.place.line) }) == false {
                admitted.append(credit.place)
            }
            if credit.certain {
                return FirstReference(admitted: admitted, admitsNone: false)
            }
        }
        return FirstReference(admitted: admitted, admitsNone: true)
    }

    /// The texts a key is listed by, as `StoredType.precedes` lists.
    private static func listing(_ key: Key) -> [String] {
        [key.module, key.kindClass == .nominal ? "0" : "1", key.typePath, key.localTo?.description ?? ""]
    }
}
