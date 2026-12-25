//
//  LawSubject.swift
//  SwiftStatsCore
//
//  One production struct, class, enum or actor and the declarations that
//  make it conform (PRD §7.11): its primary declarations (several under
//  `#if`, in one file when only that file can see the type) and the
//  production extensions resolving to it, with the file-scope `==` and `<`
//  that are its witnesses. Its pairs are the
//  kit protocols these name, a raw-value enum's `RawRepresentable`, and
//  `Codable` from `Encodable` and `Decodable` named separately; protocols
//  a named protocol implies are not pairs.
//

/// A type whose conformances law detection reads.
struct LawSubject {
    /// A declaration of the type or an extension of it.
    struct Site {
        /// The module of its file.
        let module: String
        /// Path of its file.
        let file: String
        /// Whether its file imports a module exporting the kit's protocols.
        let importsKit: Bool
        /// The declaration itself.
        let declaration: LawFileFacts.Declaration

        /// The site of `declaration` in `facts`.
        init(_ declaration: LawFileFacts.Declaration, in facts: LawFileFacts) {
            module = facts.module
            file = facts.file
            importsKit = facts.importsKit
            self.declaration = declaration
        }

        /// Path order, in NFC by its bytes (decided 2026-12-08), then line.
        static func precedes(_ lhs: Self, _ rhs: Self) -> Bool {
            if lhs.file != rhs.file {
                return NFC.precedes(lhs.file, rhs.file)
            }
            return lhs.declaration.line < rhs.declaration.line
        }
    }

    /// A protocol the type conforms to, how, and where that is first declared.
    struct Pair {
        /// The protocol, as the kit names it.
        let protocolName: String
        /// How the type comes to conform.
        let provenance: LawCheck.Provenance
        /// The first declaration that makes it conform.
        let site: Site
        /// The files that make it conform: its site's, and for a `Codable`
        /// made of an `Encodable` and a `Decodable` the other one's too.
        let files: Set<String>

        /// A conformance to `protocolName` that `site` declares, with
        /// `otherSite` for its other half, if it has one.
        init(protocolName: String, provenance: LawCheck.Provenance, site: Site, otherSite: Site?) {
            self.protocolName = protocolName
            self.provenance = provenance
            self.site = site
            files = Set([site.file, otherSite?.file].compactMap(\.self))
        }
    }

    /// A file-scope `==` or `<` taking two of the type, and where it is declared.
    struct Operator {
        /// The witness it is.
        let witness: LawFileFacts.Witness
        /// The module that declares it.
        let module: String
        /// The file that declares it.
        let file: String
        /// Whether it is `private` or `fileprivate`.
        let fileScoped: Bool

        /// Whether a conformance declared at `site`, of a type of
        /// `typeModule`, sees it, which Swift requires of a witness: in the
        /// same file when only its file can see it, else in the same module
        /// or the type's. A module never sees one declared in a module
        /// depending on it.
        func isVisible(from site: Site, typeModule: String) -> Bool {
            if fileScoped {
                return site.module == module && site.file == file
            }
            return site.module == module || typeModule == module
        }
    }

    /// The type.
    let type: LawTypeResolver.TypeName
    /// The names that bring a raw value in its package.
    let rawNames: LawRawNames
    /// Its primary declarations, in path order.
    var primaries: [Site] = []
    /// Its extensions, in path order.
    var extensions: [Site] = []
    /// The `==` and `<` production files declare for it at file scope.
    var operators: [Operator] = []

    /// Primaries first, then extensions.
    var sites: [Site] {
        primaries.sorted(by: Site.precedes) + extensions.sorted(by: Site.precedes)
    }

    /// The first primary declaring an enum whose first inherited name is a
    /// raw type, which makes it `RawRepresentable`.
    var rawValueEnum: Site? {
        primaries.sorted(by: Site.precedes).first { site in
            site.declaration.kind == .enumType
                && KitProtocols.rawValueTypes.contains(site.declaration.inherited.first ?? "")
        }
    }

    /// Whether a primary declares a class or an actor, for which Swift
    /// never synthesises `==` or hashing.
    private var isReferenceType: Bool {
        primaries.contains { $0.declaration.kind == .classType || $0.declaration.kind == .actor }
    }

    /// Whether a primary declares an enum.
    private var isEnum: Bool {
        primaries.contains { $0.declaration.kind == .enumType }
    }

    /// Whether it is an enum whose cases have no associated values, which
    /// is `Equatable` and `Hashable` without saying so.
    private var isPlainEnum: Bool {
        isEnum && primaries.contains(where: \.declaration.hasAssociatedValues) == false
    }

    /// Whether it is an enum with a raw type.
    private var hasRawType: Bool {
        primaries.contains { rawNames.namesRawType($0.declaration) }
    }

    /// Whether it has a raw type or names a protocol that makes it
    /// `RawRepresentable`.
    private var isRawRepresentable: Bool {
        hasRawType || sites.contains { rawNames.namesProtocol($0.declaration) }
    }

    /// The witnesses that make a conformance to `protocolName` custom.
    private static func witnesses(for protocolName: String) -> Set<LawFileFacts.Witness> {
        switch protocolName {
        case "Equatable":
            [.equalTo]

        case "Hashable":
            [.hashInto, .hashValue, .equalTo]

        case "Comparable":
            [.lessThan]

        case "Codable":
            [.encodeTo, .initFrom, .codingKeys]

        case "RawRepresentable":
            [.initRawValue, .rawValue]

        case "CaseIterable":
            [.allCases]

        default:
            []
        }
    }

    /// The witnesses its primaries and extensions write, and those
    /// declared for it at file scope that a conformance at `site` sees.
    func witnesses(seenFrom site: Site) -> Set<LawFileFacts.Witness> {
        let visible = operators.filter { $0.isVisible(from: site, typeModule: type.module) }.map(\.witness)
        return sites.reduce(into: Set(visible)) { result, declaring in
            result.formUnion(declaring.declaration.witnesses)
        }
    }

    /// The kit protocols it conforms to, ignoring a kit algebraic protocol
    /// named in a file that doesn't import the kit or named in `blocked`,
    /// the algebraic names the package declares a protocol for itself.
    func pairs(blocked: Set<String>) -> [Pair] {
        var pairs: [Pair] = []
        var declared: Set<String> = []
        var halves: [(name: String, site: Site)] = []
        for site in sites {
            for name in site.declaration.inherited {
                let isVisible = KitProtocols.algebraic.contains(name) == false
                    || (site.importsKit && blocked.contains(name) == false)
                if KitProtocols.knownSet.contains(name), declared.contains(name) == false, isVisible {
                    declared.insert(name)
                    pairs.append(Pair(protocolName: name, provenance: .declared, site: site, otherSite: nil))
                }
                if name == "Encodable" || name == "Decodable", halves.contains(where: { $0.name == name }) == false {
                    halves.append((name, site))
                }
            }
        }
        if declared.contains("RawRepresentable") == false, let primary = rawValueEnum {
            pairs.append(Pair(
                protocolName: "RawRepresentable",
                provenance: .rawValueEnum,
                site: primary,
                otherSite: nil
            ))
        }
        if declared.contains("Codable") == false, halves.count > 1 {
            pairs.append(Pair(
                protocolName: "Codable",
                provenance: .codable,
                site: halves[0].site,
                otherSite: halves[1].site
            ))
        }
        return pairs
    }

    /// Whether the witnesses for `pair`'s laws are hand-written: the type
    /// writes one, or Swift gives it none, so one is written where this
    /// doesn't look, such as a protocol extension or another module.
    func implementation(of pair: Pair) -> LawCheck.Implementation {
        let written = witnesses(seenFrom: pair.site)
        let isWritten = written.isDisjoint(with: Self.witnesses(for: pair.protocolName)) == false
        return isWritten || isGivenBySwift(pair) == false ? .custom : .synthesized
    }

    /// Whether `pair` compiles with no witness written. Swift synthesises
    /// one only for a conformance in the type's own file, except the `==`
    /// and hashing of an enum without associated values; the standard
    /// library's defaults for a `RawRepresentable` type work anywhere.
    private func isGivenBySwift(_ pair: Pair) -> Bool {
        let isInTypesFile = pair.files.isSubset(of: primaries.map(\.file))
        switch pair.protocolName {
        case "Equatable", "Hashable":
            return isReferenceType == false && (isInTypesFile || isRawRepresentable || isPlainEnum)

        case "Comparable":
            return isInTypesFile && isEnum && hasRawType == false

        case "Codable":
            return isInTypesFile || isRawRepresentable

        case "RawRepresentable":
            return pair.provenance != .declared

        case "CaseIterable":
            return isInTypesFile

        default:
            return false
        }
    }
}
