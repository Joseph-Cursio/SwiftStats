//
//  ReferenceCounting.swift
//  SwiftStatsCore
//
//  The counting pass of `ReferenceGraph` (M7, design §4.1, §4.3, §4.4):
//  one reference at a time, its container found and the records it counts
//  for, the family exclusion applied, each record's referrers, test
//  referrer names and family references gathered, then the reference's
//  package type (the referenced type, or the referenced member's owner)
//  for its fan-in, a family's type reference and the edges between
//  production types; and, for each non-test fan-in referrer of a
//  production type, the evidence of its `typeEdge` row (M7b, design §5.1,
//  §5.2): the OR of its references' bits, each type mention's site class
//  from SwiftStats' parse (`ReferenceSite`), its first reference and its
//  container's spelling.
//  Families are `FunctionFamily`'s, named by their ids; a production
//  family is one whose every member is production code.
//

/// Gathers the counts of `ReferenceGraph`, one reference at a time.
struct ReferenceCounting {
    /// Finds containers and targets.
    let resolver: ReferenceResolver
    /// Each record's family id, by key.
    private let familyOf: [String: String]
    /// Whether each family is a production family, by id.
    private let isProductionFamily: [String: Bool]
    /// Each record with a counted reference's referrers, by key.
    private(set) var referrers: [String: ReferenceGraph.Referrers<ReferenceContainer.Identity>] = [:]
    /// Each record's test containers' names, by key.
    private(set) var testNames: [String: [ReferenceContainer.Identity: String]] = [:]
    /// The production families' references to each other.
    private(set) var familyReferences: Set<IndexFamilyReference> = []
    /// The production families' references to package types, local ones
    /// left out.
    private(set) var familyTypeReferences: Set<IndexFamilyTypeReference> = []
    /// Each production type's referrers, by USR.
    private(set) var typeReferrers: [SpelledName: ReferenceGraph.Referrers<ReferenceGraph.TypeReferrer>] = [:]
    /// The edges between production types, by the referring type's USR.
    private(set) var typeEdges: [SpelledName: Set<SpelledName>] = [:]
    /// The evidence of each non-test referrer of a production type.
    private(set) var typeEdgeEvidence: [TypeEdgeEvidence.Pair: TypeEdgeEvidence] = [:]
    /// How many explicit type mentions had no token at their position.
    private(set) var siteNotFound = 0
    /// Classes the type mentions' sites.
    private var sites: ReferenceSite.Classifier

    /// A pass over `input`'s references.
    init(_ input: ReferenceGraph.Input) {
        resolver = ReferenceResolver(input)
        var families: [String: String] = [:]
        for family in FunctionFamily.families(input.records.map { FunctionRow($0, snapshotId: 0) }) {
            for member in family.members where families[member.key] == nil {
                families[member.key] = family.id
            }
        }
        var production: [String: Bool] = [:]
        for record in input.records {
            let family = families[record.key] ?? record.key
            production[family] = (production[family] ?? true) && record.role == .production
        }
        familyOf = families
        isProductionFamily = production
        let ownership = input.ownership
        sites = ReferenceSite.Classifier(parsed: input.parsed, occurrences: input.join.filedOccurrences) { occurrence in
            Self.namesPackageType(occurrence, in: ownership)
        }
    }

    /// Whether `occurrence`'s symbol is one of `ownership`'s package types,
    /// or a constructor whose owner is one (design §5.3's member lookup).
    static func namesPackageType(_ occurrence: IndexOccurrenceFact, in ownership: TypeOwnership) -> Bool {
        ownership.types[occurrence.usr] != nil
            || occurrence.kind == IndexSymbolKind.constructor && ownership.owner(of: occurrence.usr) != nil
    }

    /// Counts the reference `located`.
    mutating func count(_ located: OccurrenceFacts.Located) {
        let usr = located.occurrence.usr
        let container = resolver.container(of: located)
        let isTest = container.target.map(resolver.input.testModules.contains) ?? false
        // A direct call: `map(family(of:))` would copy this whole pass (the
        // resolver with its input, and every table) for each reference.
        let sourceFamily: String? = if let key = container.recordKey { family(of: key) } else { nil }
        for target in resolver.targets(of: usr, roles: located.occurrence.roles) {
            let destination = family(of: target.key)
            guard sourceFamily != destination else {
                continue
            }
            let module = resolver.recordsByKey[target.key]?.module
            if isTest {
                referrers[target.key, default: .init()].tests.insert(container.identity)
                testNames[target.key, default: [:]][container.identity] = container.name
            } else if container.target == module {
                referrers[target.key, default: .init()].sameModule.insert(container.identity)
            } else {
                referrers[target.key, default: .init()].otherModules.insert(container.identity)
            }
            if let sourceFamily, isProduction(sourceFamily), isProduction(destination) {
                familyReferences.insert(
                    IndexFamilyReference(fromFamily: sourceFamily, toFamily: destination, via: target.via)
                )
            }
        }
        countType(located, container: container, isTest: isTest, sourceFamily: sourceFamily)
    }

    /// Counts the reference `located` from `container` (in a test target
    /// when `isTest`, of `sourceFamily` when a record) against the package
    /// type it names or whose member it names.
    private mutating func countType(
        _ located: OccurrenceFacts.Located,
        container: ReferenceContainer,
        isTest: Bool,
        sourceFamily: String?
    ) {
        let usr = located.occurrence.usr
        let ownership = resolver.input.ownership
        guard let referenced = ownership.types[usr] != nil ? usr : ownership.owner(of: usr),
              let type = ownership.types[referenced] else {
            return
        }
        // A local type has no file or function in its identity, so its row
        // would read as one of a type at the top level with its name.
        if let sourceFamily, isProduction(sourceFamily), ownership.records[type.record].isLocal == false {
            familyTypeReferences.insert(IndexFamilyTypeReference(
                family: sourceFamily,
                module: type.identity.module,
                typePath: type.identity.typePath,
                typeFile: type.identity.writtenFile
            ))
        }
        if type.isProduction {
            if isTest {
                typeReferrers[referenced, default: .init()].tests.insert(.container(container.identity))
            } else if container.owner != referenced {
                let referrer: ReferenceGraph.TypeReferrer = container.owner.map { .owner($0) }
                    ?? .container(container.identity)
                if container.target == type.module {
                    typeReferrers[referenced, default: .init()].sameModule.insert(referrer)
                } else {
                    typeReferrers[referenced, default: .init()].otherModules.insert(referrer)
                }
                addEvidence(located, of: referrer, to: type, container: container)
            }
        }
        if let owner = container.owner, owner != referenced, isTest == false,
           ownership.types[owner]?.isProduction == true, type.isProduction,
           ownership.isNested(owner, referenced) == false {
            typeEdges[owner, default: []].insert(referenced)
        }
    }

    /// Adds the reference `located`, from `container`, to the evidence of
    /// `referrer`, a non-test referrer of the production type `type`
    /// (design §5.2): the placement bits (an edge exactly when
    /// `countType` adds one), then the reference class: implicit, a type
    /// mention with its site class, an enum case member, another member.
    private mutating func addEvidence(
        _ located: OccurrenceFacts.Located,
        of referrer: ReferenceGraph.TypeReferrer,
        to type: TypeOwnership.PackageType,
        container: ReferenceContainer
    ) {
        let ownership = resolver.input.ownership
        let occurrence = located.occurrence
        var bits: TypeEdgeMask = container.target == type.module ? .sameTarget : .otherTarget
        if case .owner(let owner) = referrer {
            bits.insert(container.target == ownership.types[owner]?.module ? .ownerTarget : .foreignTarget)
            if ownership.isNested(owner, type.usr) {
                bits.insert(.nested)
            } else if ownership.types[owner]?.isProduction == true {
                bits.insert(.edge)
            }
        }
        if occurrence.roles & IndexSymbolKind.Role.implicit != 0 {
            bits.insert(.implicit)
        } else if occurrence.usr == type.usr {
            bits.insert(.typeMention)
            let site = sites.site(of: located)
            if site == nil {
                siteNotFound += 1
            }
            bits.insert((site ?? .plain).bit(isForeign: bits.contains(.foreignTarget)))
        } else {
            bits.insert(occurrence.kind == IndexSymbolKind.enumConstant ? .memberCase : .member)
        }
        let pair = TypeEdgeEvidence.Pair(referrer: referrer, referenced: type.usr)
        let spelling: String? = if case .container(let identity) = referrer { identity.description } else { nil }
        let evidence = TypeEdgeEvidence(
            mask: bits,
            file: located.file,
            line: occurrence.line,
            column: occurrence.column,
            container: spelling
        )
        if typeEdgeEvidence[pair] == nil {
            typeEdgeEvidence[pair] = evidence
        } else {
            typeEdgeEvidence[pair]?.add(evidence)
        }
    }

    /// The family id of the record `key`.
    private func family(of key: String) -> String {
        familyOf[key] ?? key
    }

    /// Whether the family `family` is a production family.
    private func isProduction(_ family: String) -> Bool {
        isProductionFamily[family] ?? false
    }
}
