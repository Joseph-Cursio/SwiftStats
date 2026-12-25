//
//  LawRawNames.swift
//  SwiftStatsCore
//
//  The names that make a type `RawRepresentable` (PRD §7.11): a protocol of
//  the package that refines `RawRepresentable` or `OptionSet`, and a raw
//  type an enum names first, a typealias of one included. The standard
//  library gives such a type `==`, hashing and coding in any file. Names go
//  by their last component, wherever they are declared.
//

/// Which names in an inheritance clause bring a raw value.
struct LawRawNames {
    /// The standard library's protocols with a raw value.
    private static let protocols: Set<String> = ["RawRepresentable", "OptionSet"]
    /// Raw types that are typealiases outside the package.
    private static let aliases: Set<String> = [
        "CChar", "CSignedChar", "CUnsignedChar", "CShort", "CUnsignedShort", "CInt", "CUnsignedInt", "CLong",
        "CUnsignedLong", "CLongLong", "CUnsignedLongLong", "CFloat", "CDouble", "TimeInterval"
    ]

    /// Protocols whose types have a raw value.
    private let protocols: Set<String>
    /// Raw types an enum can name first.
    private let rawTypes: Set<String>

    /// The names the declarations and typealiases of `files` add.
    init(_ files: [LawFileFacts]) {
        let named = files.flatMap(\.aliases).map { (name: Self.last($0.name), parents: [Self.last($0.value)]) }
        let refined = files.flatMap(\.declarations).filter { $0.kind == .protocolType }.map { declaration in
            (name: Self.last(declaration.name), parents: declaration.inherited.map(Self.last))
        }
        protocols = Self.closure(of: Self.protocols, over: refined + named)
        rawTypes = Self.closure(of: KitProtocols.rawValueTypes.union(Self.aliases), over: named)
    }

    /// The last component of the dotted `name`.
    private static func last(_ name: String) -> String {
        name.split(separator: ".").last.map(String.init) ?? name
    }

    /// `known` and every name of `declared` with a parent in it, directly
    /// or through others.
    private static func closure(
        of known: Set<String>,
        over declared: [(name: String, parents: [String])]
    ) -> Set<String> {
        var found = known
        var size = 0
        while size != found.count {
            size = found.count
            for (name, parents) in declared where found.isDisjoint(with: parents) == false {
                found.insert(name)
            }
        }
        return found
    }

    /// Whether `declaration` names a protocol with a raw value.
    func namesProtocol(_ declaration: LawFileFacts.Declaration) -> Bool {
        declaration.inherited.contains { protocols.contains(Self.last($0)) }
    }

    /// Whether `declaration` is an enum that names a raw type first.
    func namesRawType(_ declaration: LawFileFacts.Declaration) -> Bool {
        declaration.kind == .enumType && declaration.inherited.first.map { rawTypes.contains(Self.last($0)) } == true
    }
}
