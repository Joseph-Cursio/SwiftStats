//
//  CrossCheckFactsGen+ReadingLocals.swift
//  SwiftStatsCoreTests
//
//  The fourth decision of `withReading` (M7b, design §3.5): the USRs that the
//  report's records give the functions the pool's local types are in. The
//  facts say only which type each USR is; the records say why. "An index
//  type's function is the one with the longest stored USR (a subscript's
//  getter's too) that the type's begins with."
//
//  A type's row gets a USR built on its function's as the compiler builds it,
//  and a nested function's USR is built on the one around it. The record then
//  has that USR, or has it as its accessor's, or an Objective-C one, or none.
//  From the decision alone, a type is compared by its function when its
//  record has the USR in either place, the syntax side has the type and M7
//  has one row of it. Two rows of one type are two types of one name in the
//  function, "which SCM merges". Every other type goes by the three parts.
//
//  Two functions have a `Collector`, and two others a `Bolt`. A `typeEdge`
//  row names one USR of its key, which the drawn row doesn't say: its ends
//  take their keys' USRs in turn.
//

import PropertyBased
@testable import SwiftStatsCore

extension CrossCheckFactsGen {
    /// The functions around the pool's local types, and which has a type of
    /// its own.
    struct ReadingFunctions: Sendable {
        /// The functions, each after the one it is nested in.
        static let keys = [
            "Core.Alpha.make()", "Core.Beta.make()", "Core.helper()", "Ext.Echo.make()", nestRecord, leafRecord,
            tuckedRecord, spoolRecord, reedRecord, ringFunctions.first, ringFunctions.second
        ]
        /// The function each nested one is nested in.
        static let parents = [
            nestRecord: "Ext.Echo.make()", leafRecord: "Core.Beta.make()", reedRecord: spoolRecord
        ]
        /// The USR each function's local types' begin with.
        static let starts = keys.enumerated().reduce(into: [String: String]()) { starts, function in
            let around = parents[function.element].flatMap { starts[$0] } ?? "s:"
            starts[function.element] = "\(around)f\(function.offset)."
        }

        /// Each function's form, by key.
        let forms: [String: FunctionNaming]

        /// The USRs of the function records.
        var usrs: [IndexRecordUSR] {
            Self.keys.map { (forms[$0] ?? .absent).entry(of: $0, start: Self.starts[$0] ?? "") }
        }

        /// Whether the record of the function `key` is among `records` and
        /// has the USR its local types' begin with.
        func isNamed(_ key: String, among records: [String: CrossCheckFacts.FunctionType]) -> Bool {
            records[key] != nil && forms[key]?.isNamed == true
        }
    }

    /// Each function's form in one draw: the USR four times in seven, and an
    /// accessor's once.
    static let functionForms = Pick.element(of: [
        FunctionNaming.usr, .usr, .usr, .usr, .accessor, .objectiveC, .absent
    ])
    .array(of: ReadingFunctions.keys.count...ReadingFunctions.keys.count)
    .map { forms in
        ReadingFunctions(forms: Dictionary(uniqueKeysWithValues: zip(ReadingFunctions.keys, forms)))
    }

    /// The pool's type each drawn USR is of.
    private static let owners = Dictionary(uniqueKeysWithValues: pool.enumerated().flatMap { place, identity in
        (0..<sharedUSRs).map { ("s:\(place).\($0)", identity) }
    })

    /// The label of a local type compared by its function.
    static let apartType = "a local type told apart by its function"
    /// The label of two of one name, each so.
    static let apartNamesakes = "two local types of one name told apart"
    /// The label of two rows of one name in one function.
    static let namesakesTogether = "two local types of one name in one function"
    /// The label of a type whose function's record has no USR it begins with.
    static let unnamedFunction = "a local type whose function has no USR or an Objective-C one"
    /// The label of a type told apart by a getter's USR.
    static let accessorType = "a local type told apart by an accessor's USR"
    /// The label of a type told apart in a function nested in one with a USR.
    static let nestedType = "a local type told apart in a function nested in one with a USR"
    /// The label of a `typeEdge` row, of a run with a rule, that names one.
    static let apartEnd = "a type edge naming a local type told apart"
    /// What a property that reads a report must reach of them.
    static let readingLocalLabels = [
        apartType, apartNamesakes, namesakesTogether, unnamedFunction, accessorType, nestedType,
        apartEnd
    ]

    /// Gives the rows of the local types in `facts` USRs built on their
    /// functions', and states which types `functions` tells apart, in
    /// `localTypes` and the keys of the `typeEdge` rows. Gives those types by
    /// USR.
    static func nameFunctions(
        _ functions: ReadingFunctions,
        in facts: inout CrossCheckFacts
    ) -> [SpelledName: SyntaxTypeIdentity] {
        let held = Set(facts.syntaxTypes.map(\.identity))
        let counts = Dictionary(grouping: facts.indexTypes.compactMap { owners[$0.usr] }, by: \.self)
            .mapValues(\.count)
        var stated: [SpelledName: SyntaxTypeIdentity] = [:]
        var ends: [CrossCheckKey: [String]] = [:]
        facts.indexTypes = facts.indexTypes.map { row in
            guard let identity = owners[row.usr] else {
                return row
            }
            let usr = (ReadingFunctions.starts[identity.localTo] ?? "") + row.usr
            let isApart = functions.isNamed(identity.localTo, among: facts.functionTypes) && held.contains(identity)
                && counts[identity] == 1
            if isApart {
                stated[SpelledName(usr)] = identity
            }
            ends[CrossCheckKey(row), default: []].append(isApart ? identity.localTo : "")
            return CrossCheckSamples.indexType(identity, usr: usr, cycle: row.cycle)
        }
        facts.tellApart(stated)
        facts.typeEdges = facts.typeEdges.enumerated().map { place, row in
            CrossCheckFacts.TypeEdge(
                target: key(row.target, turn: place, among: ends),
                source: row.source.map { key($0, turn: place / sharedUSRs, among: ends) },
                container: row.container,
                mask: row.mask,
                file: row.file,
                line: row.line,
                column: row.column
            )
        }
        return stated
    }

    /// `key` with the function of the one of its USRs whose turn it is.
    private static func key(
        _ key: CrossCheckKey,
        turn: Int,
        among ends: [CrossCheckKey: [String]]
    ) -> CrossCheckKey {
        var key = key
        if let functions = ends[key] {
            key.localTo = functions[turn % functions.count]
        }
        return key
    }

    /// What `functions` says of the local types in `facts`, of which it tells
    /// `stated` apart.
    static func localLabels(
        _ functions: ReadingFunctions,
        _ stated: [SpelledName: SyntaxTypeIdentity],
        in facts: CrossCheckFacts
    ) -> Set<String> {
        var labels: Set<String> = []
        let apart = Set(stated.values)
        let rows = facts.indexTypes.map(\.usr)
        for identity in facts.syntaxTypes.map(\.identity) {
            guard let start = ReadingFunctions.starts[identity.localTo],
                  let place = pool.firstIndex(of: identity) else {
                continue
            }
            let count = rows.count { $0.hasPrefix("\(start)s:\(place).") }
            let isNamed = functions.isNamed(identity.localTo, among: facts.functionTypes)
            if isNamed, count == sharedUSRs {
                labels.insert(namesakesTogether)
            }
            if count == 1, functions.forms[identity.localTo]?.isNamed == false {
                labels.insert(unnamedFunction)
            }
            guard apart.contains(identity) else {
                continue
            }
            labels.insert(apartType)
            if functions.forms[identity.localTo] == .accessor {
                labels.insert(accessorType)
            }
            if let around = ReadingFunctions.parents[identity.localTo],
               functions.isNamed(around, among: facts.functionTypes) {
                labels.insert(nestedType)
            }
            if apart.contains(where: { $0 != identity && CrossCheckKey($0) == CrossCheckKey(identity) }) {
                labels.insert(apartNamesakes)
            }
        }
        return labels
    }
}
