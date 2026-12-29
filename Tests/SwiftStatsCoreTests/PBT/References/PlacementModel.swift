//
//  PlacementModel.swift
//  SwiftStatsCoreTests
//
//  Which subscripts get their parameter counts through their accessors
//  (M7b, design 2.2): SwiftCodeMetrics has no record for a subscript with
//  explicit accessors and puts its parameters on an accessor, so SwiftStats
//  takes them back from the first accessor that carries them. Written from
//  section 2.2 of the design, its settled readings and the signatures of
//  the types. Its author had not read `FunctionCouplingMapper`, its
//  placement, `SyntaxRecordJoin` or any test of them.
//
//  Readings:
//  - The first accessor in source order is a minimum by line, then column,
//    over the accessors that carry counts, not over all of them.
//  - An accessor carries counts when it joined a SwiftCodeMetrics record of
//    a module analysed for coupling whose parameters aren't nil. Counts
//    that are all 0 are counts. Its record's status plays no part.
//  - A subscript none of whose accessors carries counts isn't in the
//    result, and neither is one that joined a record of its own.
//  - Open: the words don't say which of two accessors at one line and
//    column is first, as one source has no such two. Here it is the one
//    listed first.
//

@testable import SwiftStatsCore

/// The design's placement of a subscript's parameter counts.
enum PlacementModel {
    /// What a record that owns others declares.
    enum OwnerKind: Sendable, Hashable, CaseIterable {
        /// A `subscript`.
        case `subscript`
        /// A `func`.
        case function
        /// An `init`.
        case initializer
    }

    /// A SwiftStats record whose parent is an owner.
    struct Child {
        /// Whether it is an accessor; a nested `func` isn't.
        let isAccessor: Bool
        /// The line it starts on.
        let line: Int
        /// The column it starts at.
        let column: Int
        /// Whether it joined a SwiftCodeMetrics record.
        let isJoined: Bool
        /// Whether that record's module was analysed for coupling.
        let isAnalysed: Bool
        /// That record's parameter counts, nil when it has none.
        let parameters: ParameterKinds?

        /// The counts it gives its owner, nil when it gives none.
        var carried: ParameterKinds? {
            isAccessor && isJoined && isAnalysed ? parameters : nil
        }
    }

    /// A SwiftStats record and the records whose parent it is.
    struct Owner {
        /// Its place in the package's list of records.
        let place: Int
        /// What it declares.
        let kind: OwnerKind
        /// Whether it joined a SwiftCodeMetrics record of its own.
        let isJoined: Bool
        /// The records whose parent it is, in any order.
        let children: [Child]
    }

    /// The coupling each placed subscript of `owners` gets, by its place.
    static func placements(of owners: [Owner]) -> [Int: FunctionCoupling] {
        var placed: [Int: FunctionCoupling] = [:]
        for owner in owners where owner.kind == .subscript && owner.isJoined == false {
            if let parameters = firstCarried(among: owner.children) {
                placed[owner.place] = FunctionCoupling(
                    status: .placed,
                    fanOut: nil,
                    parameters: parameters,
                    common: nil
                )
            }
        }
        return placed
    }

    /// The counts of the first of `children`, by line and then column,
    /// that carries any.
    private static func firstCarried(among children: [Child]) -> ParameterKinds? {
        var first: Child?
        for child in children where child.carried != nil {
            guard let held = first else {
                first = child
                continue
            }
            if (child.line, child.column) < (held.line, held.column) {
                first = child
            }
        }
        return first?.carried
    }
}
