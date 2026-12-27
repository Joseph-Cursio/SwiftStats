//
//  CrossCheckFacts+LocalTypes.swift
//  SwiftStatsCore
//
//  Which local types of one name are the same on both sides (M7b, design
//  §3.5). Types local to different functions share M7's three-part
//  identity, but a syntax type names its function by key, and the USR of a
//  type local to a function starts with the function's own USR
//  (`s:4Core4HostV5firstSiyF` + `9CollectorL_V`), which its record holds.
//  So a USR is the local type of its key whose function has the longest USR
//  it starts with, when no other USR of that key is. Those are compared by
//  that function too. The rest go by the three-part key alone: two types of
//  one name in one function, which SwiftCodeMetrics counts as one; types in
//  an initial value, a default value of an enum case or attributes, which
//  are no record; and those of a function with no USR, or with an
//  Objective-C one, which its local types' USRs don't start with.
//

extension CrossCheckFacts {
    /// The local types whose function both sides name.
    struct LocalTypes: Sendable {
        /// The syntax type each USR is.
        private(set) var byUSR: [SpelledName: SyntaxTypeIdentity] = [:]
        /// Those syntax types.
        private(set) var identities: Set<SyntaxTypeIdentity> = []

        /// No local types.
        init() {
            // Every type goes by the three-part key.
        }

        /// Those of `syntaxTypes` and `indexTypes`, by the USRs `records`
        /// hold.
        init(_ syntaxTypes: [SyntaxType], indexTypes: [IndexTypeRow], records: [IndexRecordUSR]) {
            var functions: [SpelledName: String] = [:]
            for record in records {
                for usr in [record.usr, record.usrAccessor].compactMap(\.self) {
                    functions[SpelledName(usr)] = record.key
                }
            }
            let locals = Set(syntaxTypes.map(\.identity).filter { $0.localTo.isEmpty == false })
            let keys = Set(locals.map(CrossCheckKey.init))
            var found: [SyntaxTypeIdentity: [SpelledName]] = [:]
            for row in indexTypes where keys.contains(CrossCheckKey(row)) {
                if let function = Self.function(of: row.usr, in: functions) {
                    let identity = SyntaxTypeIdentity(
                        module: row.module,
                        typePath: row.typePath,
                        typeFile: row.typeFile ?? "",
                        kindClass: .nominal,
                        localTo: function
                    )
                    if locals.contains(identity) {
                        found[identity, default: []].append(SpelledName(row.usr))
                    }
                }
            }
            for (identity, usrs) in found where usrs.count == 1 {
                byUSR[usrs[0]] = identity
                identities.insert(identity)
            }
        }

        /// The key, among `functions`, of the one with the longest USR that
        /// `usr` starts with; nil when there is none.
        private static func function(of usr: String, in functions: [SpelledName: String]) -> String? {
            var start = Substring(usr).dropLast()
            while start.isEmpty == false {
                if let key = functions[SpelledName(String(start))] {
                    return key
                }
                start = start.dropLast()
            }
            return nil
        }

        /// `key`, of the type `usr`, with its function when that is known.
        func key(_ key: CrossCheckKey, usr: String) -> CrossCheckKey {
            var key = key
            key.localTo = byUSR[SpelledName(usr)]?.localTo ?? ""
            return key
        }
    }

    /// The key the syntax type `identity` is compared by.
    func key(of identity: SyntaxTypeIdentity) -> CrossCheckKey {
        var key = CrossCheckKey(identity)
        key.localTo = localTypes.identities.contains(identity) ? identity.localTo : ""
        return key
    }

    /// The key the `typeIndex` row `row` is compared by.
    func key(of row: IndexTypeRow) -> CrossCheckKey {
        localTypes.key(CrossCheckKey(row), usr: row.usr)
    }
}
