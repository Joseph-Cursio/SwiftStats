//
//  CouplingOwners.swift
//  SwiftStatsCore
//
//  The owning type of a function family's root, for hidden coupling (M7,
//  design §4.3, §8.1): a package-declared type, read from the snapshot's
//  index results. A root the scan places in a type or an extension (it
//  has a type path) and holding a Swift USR is owned by the production
//  type whose USR is the longest proper prefix of its own: a member's USR
//  begins with its context's mangling, and an extension member's context
//  is the extended type's mangling (followed by the extension's module
//  and `E`), so ownership follows the USR, as §4.3's `extendedBy` rule
//  does, whatever the extension's head is spelled as (a qualified name, a
//  typealias) and whichever target declares the type. A type with an
//  Objective-C USR (a class that inherits from `NSObject`, say) owns the
//  roots whose Swift USRs begin with its own mangling (`MangledTypes`,
//  issue 111), and an `@objc` member an extension declares names its type
//  in its `c:` USR. An extension of a type the package doesn't declare
//  (`Array`, or another module's type of a name a package target declares
//  too) has no owner. Any other root without a Swift USR (none, or a `c:`
//  one) is owned only by the production type its own target, type path and
//  type file name, its path spelled with the same bytes. Free functions, and the local functions and local types'
//  members the scan gives no type path, have no owning type. A root's USR
//  is its record's by key, the first record's holding one for a key several
//  records hold.
//

/// The owning types of families' roots.
struct CouplingOwners {
    /// The prefix of a Swift USR.
    private static let swiftPrefix = "s:"

    /// The production types, by identity: several when only the bytes of
    /// their type paths tell them apart.
    private let types: [TypeIdentity: [TypeIdentity]]
    /// The production types by USR, and those with Objective-C USRs by how
    /// their members' Swift USRs begin too; the first by identity when
    /// several share one.
    private let typesByUSR: [SpelledName: TypeIdentity]
    /// The lengths of what `typesByUSR` holds, longest first.
    private let lengths: [Int]
    /// The records' primary USRs by key, the first record's holding one
    /// for a key several records hold.
    private let usrs: [String: String]

    /// The owners `index`'s production types give.
    init(index: IndexReport) {
        let identified = index.types.map { type in
            (
                usr: type.usr,
                identity: TypeIdentity(module: type.module, typePath: type.typePath, typeFile: type.typeFile ?? "")
            )
        }
        types = Dictionary(grouping: identified.map(\.identity)) { $0 }
        let mangled = identified.flatMap { type in
            MangledTypes.memberPrefixes(ofType: type.usr, typePath: type.identity.typePath).map { ($0, type.identity) }
        }
        let named = (identified.map { ($0.usr, $0.identity) } + mangled).map { (SpelledName($0.0), $0.1) }
        typesByUSR = Dictionary(named) { first, _ in first }
        lengths = Set(typesByUSR.keys.map(\.text.count)).sorted(by: >)
        usrs = Dictionary(index.records.compactMap { record in record.usr.map { (record.key, $0) } }) { first, _ in
            first
        }
    }

    /// Whether one of `first` and `second` is nested in the other (design
    /// §8.1's Y), by their paths alone (`TypeIdentity.isNested(in:)`): in the
    /// same target, one type path the other's followed by `.`, backticks
    /// aside, the outer type not file-scoped or file-scoped in the inner
    /// one's file, so a `private` type nested in a plain one is nested in it.
    /// The type cycles take nesting from the index instead (`TypeOwnership`),
    /// so an extension that names its type by a module, a typealias or
    /// generic arguments isn't seen through here.
    static func isNested(_ first: TypeIdentity, _ second: TypeIdentity) -> Bool {
        first.isNested(in: second) || second.isNested(in: first)
    }

    /// The owning type of `family`'s root (a computed property's first
    /// accessor); nil when it has none.
    func owner(of family: FunctionFamily) -> TypeIdentity? {
        let row = family.root ?? family.members[0]
        guard let path = row.typePath, path.isEmpty == false else {
            return nil
        }
        if let usr = usrs[row.key] {
            if usr.hasPrefix(Self.swiftPrefix) {
                return owner(ofUSR: usr)
            }
            if MangledTypes.isExtensionMember(usr) {
                return MangledTypes.extendedType(ofMember: usr).flatMap { typesByUSR[SpelledName($0)] }
            }
        }
        let identity = TypeIdentity(module: row.module, typePath: path, typeFile: row.typeFile ?? "")
        return types[identity, default: []].first { $0.isSameType(as: identity) }
    }

    /// The production type whose USR, or whose members' beginning, is the
    /// longest proper prefix of `usr`; nil when none is.
    private func owner(ofUSR usr: String) -> TypeIdentity? {
        let count = usr.count
        for length in lengths where length < count {
            if let type = typesByUSR[SpelledName(String(usr.prefix(length)))] {
                return type
            }
        }
        return nil
    }
}
