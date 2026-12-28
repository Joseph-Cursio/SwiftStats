//
//  CodingSupport.swift
//  SwiftStatsCore
//
//  Which unused declarations the `Codable` code the compiler writes may use
//  (M7, PRD §7.6a). The compiler records no `init(from:)` or `encode(to:)`
//  it writes in the index, so outskirts can't see what they use. It keeps a
//  `CodingKeys` enum when it finds that the type is `Codable`, which it
//  can't when the type is so through a protocol or a superclass from
//  outside the package. Nor does it know that `decode(_:forKey:)` and its
//  kin on the keyed containers are picked for a property's type. No fact
//  tells whether such a declaration is really used, so this only says that
//  it may be.
//

/// Tells the `Codable` support the compiler's own code may use.
enum CodingSupport {
    /// The name the compiler looks a type's keys up by.
    private static let keysName = "CodingKeys"
    /// The protocol an enum of keys conforms to.
    private static let keyProtocol = "CodingKey"
    /// An enum's kind in outskirts' output.
    private static let enumKind = "enum"
    /// An instance method's kind in outskirts' output.
    private static let methodKind = "function.method.instance"
    /// The methods a written `init(from:)` calls on a keyed container.
    private static let decodingNames: Set = ["decode(_:forKey:)", "decodeIfPresent(_:forKey:)"]
    /// The methods a written `encode(to:)` calls on one.
    private static let encodingNames: Set = ["encode(_:forKey:)", "encodeIfPresent(_:forKey:)"]
    /// The kinds of type others inherit from or conform to.
    private static let inheritedKinds: Set<TypeKind> = [.actor, .classType, .protocolType]
    /// What an enum can have as raw type without being `Codable`, and
    /// `AnyObject`.
    private static let plainTypes: Set = [
        "AnyObject", "Character", "Double", "Float", "Float16", "Float80", "Int", "Int128", "Int16", "Int32", "Int64",
        "Int8", "String", "UInt", "UInt128", "UInt16", "UInt32", "UInt64", "UInt8"
    ]
    /// Swift's own protocols that make no type `Codable`, and those types.
    private static let plainNames = Set(
        StandardProtocols.names.subtracting(["Decodable", "Encodable"]).union(plainTypes).map(SpelledName.init)
    )

    /// Whether `entry` is the `CodingKeys` of a type that may be `Codable`
    /// for all outskirts knows, by the scan's `types`, or an overload a
    /// keyed container's caller may pick.
    static func holds(_ entry: PeripheryEntry, types: [TypeRecord]) -> Bool {
        switch entry.kind {
        case enumKind:
            holdsKeys(entry, types: types)

        case methodKind:
            decodingNames.contains(entry.name) && entry.ids.contains(where: USRKinds.isInKeyedDecodingContainer)
                || encodingNames.contains(entry.name) && entry.ids.contains(where: USRKinds.isInKeyedEncodingContainer)

        default:
            false
        }
    }

    /// Whether `entry`, an enum, is the `CodingKeys` of a type that reaches
    /// a name from outside the package.
    private static func holdsKeys(_ entry: PeripheryEntry, types: [TypeRecord]) -> Bool {
        guard entry.name == keysName, let file = entry.file else {
            return false
        }
        let position = SourcePosition(line: entry.line, column: entry.column)
        let holding = types.filter { type in
            type.kind == .enumType && type.file == file && type.range.contains(position)
        }
        guard let keys = holding.max(by: { $0.range.start < $1.range.start }),
            keys.conformances.contains(keyProtocol), keys.name.hasSuffix("." + keysName) else {
            return false
        }
        let owner = SpelledName(String(keys.name.dropLast(keysName.count + 1)))
        return reachesOutside(types.filter { $0.module == keys.module && SpelledName($0.name) == owner }, types: types)
    }

    /// Whether `declarations`, a type's own and its extensions', conform or
    /// inherit, directly or through what `types` declares, to a name that
    /// `types` doesn't declare and that isn't one of Swift's own protocols,
    /// `AnyObject` or a raw type.
    private static func reachesOutside(_ declarations: [TypeRecord], types: [TypeRecord]) -> Bool {
        let byName = Dictionary(grouping: types) { SpelledName($0.name) }
        var pending = declarations.flatMap(\.conformances)
        var seen: Set<SpelledName> = []
        while let name = pending.popLast().map(SpelledName.init) {
            guard seen.insert(name).inserted else {
                continue
            }
            let named = byName[name, default: []]
            if named.contains(where: { inheritedKinds.contains($0.kind) }) {
                pending += named.flatMap(\.conformances)
            } else if plainNames.contains(name) == false {
                return true
            }
        }
        return false
    }
}
