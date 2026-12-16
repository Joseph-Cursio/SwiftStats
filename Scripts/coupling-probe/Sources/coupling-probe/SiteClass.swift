//
//  SiteClass.swift
//  coupling-probe
//
//  The five site classes of M7b design §5.3, spelled as the checker reads
//  them (their raw values): a qualifier of a nested type, a default value or
//  attribute argument, an attribute's name (erratum E10), an extension's
//  generic arguments or `where` clause, and any other site.
//

/// Where a type mention sits.
enum SiteClass: String {
    /// In an attribute's name, its generic arguments included (§5.3, erratum E10: between steps 3 and 4).
    case attributeName
    /// In an extension's extended-type generic arguments or its `where` clause (§5.3 step 4).
    case extensionHead
    /// Any other site (§5.3 step 5).
    case plain
    /// A qualifier of a nested type (§5.3 step 2, with erratum E6).
    case qualifier
    /// In a parameter's default value or an attribute's arguments (§5.3 step 3).
    case signature
}
