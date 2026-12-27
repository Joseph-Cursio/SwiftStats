//
//  CrossCheckFacts+TellApart.swift
//  SwiftStatsCoreTests
//
//  The cross-check's fact of which local types both sides name the function
//  of (M7b, design §3.5), made from a plain statement of it. The product has
//  only its own reading to make one, so this gives that the plainest input
//  there is: each type alone in a function whose USR is the type's less its
//  last character. A test that judges the reading compares the statement
//  itself with what was read, never what this makes of it.
//

@testable import SwiftStatsCore

extension CrossCheckFacts {
    /// Has the local types `stated`, each by its one USR, and no other,
    /// compared by their functions.
    mutating func tellApart(_ stated: [SpelledName: SyntaxTypeIdentity]) {
        localTypes = LocalTypes(
            stated.values.map(CrossCheckSamples.syntaxType),
            indexTypes: stated.map { CrossCheckSamples.indexType($0.value, usr: $0.key.text, cycle: nil) },
            records: stated.map { usr, identity in
                .naming(identity.localTo, usr: String(usr.text.dropLast()), accessor: nil)
            }
        )
    }
}
