//
//  IndexAdapter+Locals.swift
//  SwiftStatsCore
//
//  The USRs the read records define local, which the `periphery` collector
//  classes local variables by (M7, design §5.3).
//

extension IndexAdapter {
    /// The USRs that `snapshot`'s records define with the local property.
    static func localUSRs(in snapshot: IndexSnapshot) -> Set<SpelledName> {
        var usrs: Set<SpelledName> = []
        for record in snapshot.records {
            for occurrence in record.occurrences
            where occurrence.roles & IndexSymbolKind.Role.definition != 0
                && occurrence.properties & IndexSymbolKind.Property.local != 0 {
                usrs.insert(occurrence.usr)
            }
        }
        return usrs
    }
}
