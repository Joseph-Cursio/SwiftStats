//
//  SyntaxTypeJoin.swift
//  SwiftStatsCore
//
//  Joins SwiftCodeMetrics' types to SwiftStats' type records (M7b, design
//  §3.2–§3.4, §3.7). Extensions join by position only: each
//  SwiftCodeMetrics extension fact, unresolved ones included, joins the
//  extension record of its file that starts where it starts, else the
//  innermost one holding its start. A nominal type joins the records of
//  its target with its path, backticks aside, in its file when
//  SwiftCodeMetrics keys it by file: for a record nested in an extension,
//  the path SwiftCodeMetrics gives it, the path of the type holding the
//  extension's fact followed by the record's own components after the
//  extension's; for a local type, the records of its path inside the
//  SwiftStats record that its enclosing SwiftCodeMetrics function joined.
//  SwiftCodeMetrics merges every declaration of one key, so one type may
//  join several records: the first by file in the walk's order
//  (`NFC.precedes`, code point order breaking a tie), then start, is the
//  primary, the declaration SwiftCodeMetrics reads first, and the rest
//  its variants. Whatever joins nothing is a warning. The file imports
//  SwiftCodeMetrics, so it never spells the four names both modules
//  declare (design §1.5).
//

import SwiftCodeMetrics

/// Joins SwiftCodeMetrics' types and extensions to SwiftStats' type records.
enum SyntaxTypeJoin {
    /// One SwiftCodeMetrics extension fact and the record it joined.
    struct Fact: Hashable, Sendable {
        /// Its target's place in `PackageSyntax.modules`.
        let module: Int
        /// The place, in its module's types, of the type holding it; nil
        /// for an unresolved extension.
        let holder: Int?
        /// Its file.
        let file: String
        /// Its tree bytes.
        let range: Range<Int>
        /// The extended type, as written.
        let extendedType: String
        /// The extension record it joined, by its place in the type
        /// records; nil when none.
        var record: Int?
    }

    /// The outermost extension record holding a type record.
    struct Extended: Hashable, Sendable {
        /// The extension record, by its place in the type records.
        let record: Int
        /// The entry, by its place, of the type holding the fact it joined.
        let entry: Int
    }

    /// One SwiftCodeMetrics type and the records it joined.
    struct Entry: Hashable, Sendable {
        /// Its target's place in `PackageSyntax.modules`.
        let module: Int
        /// Its place in its module's types.
        let result: Int
        /// Whether it is an extension group.
        let isGroup: Bool
        /// The nominal records it joined, by their places in the type
        /// records, the primary first.
        var records: [Int] = []
        /// Its extension facts, by their places in `Joined.facts`.
        var facts: [Int] = []
        /// For a local type, the SwiftStats key of its enclosing function's
        /// record, or SwiftCodeMetrics' key when that joins none; empty
        /// otherwise.
        var localTo = ""
        /// The path its identity stores: SwiftCodeMetrics', spelled as its
        /// primary record spells it (erratum E12); an extension group's as
        /// SwiftCodeMetrics writes it, or in the first in code point order
        /// of the canonically equal spellings its extensions write.
        var typePath = ""
    }

    /// What the joins made of every SwiftCodeMetrics type.
    struct Joined: Sendable {
        /// Every SwiftCodeMetrics type, module by module in walk order,
        /// each module's in SwiftCodeMetrics' order.
        let entries: [Entry]
        /// Every extension fact, as the entries list them, then each
        /// module's unresolved extensions.
        let facts: [Fact]
        /// The fact each extension record joined, by the record's place.
        let factOfRecord: [Int: Int]
        /// The warnings of design §3.7 the joins give.
        let problems: [FunctionCouplingMapper.Problem]
        /// The type records with their tree bytes.
        let placed: PlacedRecords
    }

    /// `syntax`'s types joined to `types`, placed by `offsets`, local types
    /// through the function join `functions`, names mapped by `names`.
    static func join(
        _ syntax: PackageSyntax,
        types: [TypeRecord],
        functions: SyntaxRecordJoin.Joined,
        offsets: TreeOffsets,
        names: ModuleNames
    ) -> Joined {
        let placed = PlacedRecords(types, offsets: offsets)
        var state = SyntaxTypeJoinState(syntax: syntax, placed: placed, names: names)
        state.joinExtensions()
        state.joinNominals(functions: functions, offsets: offsets)
        return Joined(
            entries: state.entries,
            facts: state.facts,
            factOfRecord: state.factOfRecord,
            problems: state.problems,
            placed: placed
        )
    }

    /// The innermost of `candidates`, places of records whose tree bytes
    /// are `ranges`: the one starting last, the shorter breaking a tie.
    static func innermost(_ candidates: [Int], ranges: [Range<Int>?]) -> Int? {
        candidates.max { lhs, rhs in
            guard let left = ranges[lhs], let right = ranges[rhs] else {
                return false
            }
            if left.lowerBound != right.lowerBound {
                return left.lowerBound < right.lowerBound
            }
            return left.upperBound > right.upperBound
        }
    }
}
