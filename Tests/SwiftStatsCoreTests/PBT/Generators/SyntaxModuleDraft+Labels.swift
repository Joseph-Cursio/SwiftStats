//
//  SyntaxModuleDraft+Labels.swift
//  SwiftStatsCoreTests
//
//  The classes a drafted package falls in (M7b, design §9.4, census), read
//  from the draft alone, so a thousand draws cost no scan: each kind held;
//  a nested type, one nested through an extension, a file-scoped type, a
//  local type, two local types sharing a name in one target, a local type's
//  method naming a type it gives an edge to, an extension group, a struct
//  nested in one, one extending an external type, one extended in two
//  files; each form among the kept references, and a reference into
//  another target; a 2-cycle and a cycle of three or more among the kept
//  references inside one target outside a nesting family (a family's own
//  references are no edges, Spec §9.4), by `ReachabilityModel`; several
//  targets, a target of several files, the dashed target, a test target
//  holding a type, a file named in NFD, two files of a target whose NFC
//  order and raw-byte order disagree (both read from the files' names), a
//  conditional import, two cycles of one size (the numbering's tie-break),
//  a twin declaration of another kind than its type's, and a platform name
//  spelled `Swift.<Name>` where the module declares `<Name>`.
//

import Foundation

extension SyntaxModuleDraft {
    /// What the census and the properties count when several targets are
    /// held.
    static let severalTargets = "several targets"
    /// When a target has more than one file.
    static let severalFiles = "a target with several files"
    /// When the dashed target is held.
    static let dashedTarget = "the dashed target"
    /// When the third target is a test target holding a type.
    static let testTarget = "a test target"
    /// When a held target's file is named in NFD: its name's bytes aren't
    /// its NFC's.
    static let nfdFileName = "a file name in NFD"
    /// When a held target has two files whose names order one way by
    /// their raw UTF-8 bytes and the other by their NFC's.
    static let nfcOrderDiffers = "NFC order differs from raw-byte order"
    /// When a file imports under `#if`.
    static let conditionalImport = "a conditional import"
    /// When a type is nested.
    static let nestedType = "a nested type"
    /// When a type is nested through an extension of its parent.
    static let extensionNested = "a type nested through an extension"
    /// When a top-level type is `private`.
    static let fileScopedType = "a file-scoped type"
    /// When a local type is declared.
    static let localType = "a local type"
    /// When two local types of one target share a name.
    static let sharedLocal = "two local types sharing a name"
    /// When a local type's member is a method whose parameter names a
    /// type it gives an edge to (`givesEdge(_:held:)`).
    static let localSignature = "a local member of form signature"
    /// When an extension group is declared.
    static let groupType = "an extension group"
    /// When a group extension declares a struct nested in the extended
    /// type.
    static let groupNested = "a struct nested in an extension group"
    /// When a group extension extends `externalName`, a type neither its
    /// module nor the platform table declares.
    static let groupExternal = "a group extending an unknown external type"
    /// When two group extensions of one target extend one type in two of
    /// its files: one group, whose place is its first file's
    /// (`holdsGroupInTwoFiles`).
    static let groupTwoFiles = "a group extended in two files"
    /// When a reference names a type of another target.
    static let crossTarget = "a reference into another target"
    /// When a top-level slot is declared again under `#if`, of another
    /// kind (`holdsTwinOfAnotherKind`).
    static let twinType = "a twin declaration"
    /// When a slot names the platform type spelled `Swift.<Name>` where
    /// its module declares a type `<Name>` that the plain name would
    /// resolve to, outside the slot's family: top level, or nested in a
    /// class of a superclass chain around the use (`holdsShadowedUse`).
    static let platformSpelled = "a platform name spelled Swift.<Name>"
    /// When two cycles of one size are closed (the numbering's
    /// tie-break, by first member).
    static let sameSizeCycles = "two cycles of one size"
    /// When the kept references inside a target close a 2-cycle.
    static let twoCycle = "a 2-cycle"
    /// When they close a cycle of three or more.
    static let longCycle = "a cycle of three or more"

    /// The dashed target's place.
    static let dashedPlace = 2
    /// A 2-cycle's size.
    static let pairCycle = 2

    /// The cycles the kept references close inside one target, outside a
    /// nesting family, by `ReachabilityModel`, references into a `private`
    /// family left out: SwiftCodeMetrics resolves those only in their own
    /// file, so a draft's cycle through one may not be a stored cycle
    /// (the properties fire their cycle classes from what was stored).
    var draftCycles: [Set<Int>] {
        let held = resolved
        let edges = keptReferences.compactMap { _, reference -> (Int, Int)? in
            guard let source = held[reference.source], let target = held[reference.target],
                  source.target == target.target, source.root != target.root,
                  held[target.root]?.fileScoped != true else {
                return nil
            }
            return (reference.source, reference.target)
        }
        return ReachabilityModel.components(nodes: Array(held.keys), edges: edges)
    }

    /// The classes this draft falls in, each once.
    var labels: [String] {
        let held = resolved
        let types = Array(held.values)
        var found = Set(types.map { Self.label($0.kind) })
        let kept = keptReferences.map(\.reference)
        found.formUnion(kept.map { Self.label($0.form) })
        let cycles = draftCycles
        let placed = placedLocals
        let localTargets = placed.map { placedTarget(of: $0, held: held) }
        let localNames = zip(localTargets, placed.map(\.name)).map { "\($0)-\($1)" }
        let names = (0..<targetCount).map(fileNames(of:))
        let checks: [(Bool, String)] = [
            (targetCount > 1, Self.severalTargets),
            (fileCounts.prefix(targetCount).contains { $0 > 1 }, Self.severalFiles),
            (targetCount > Self.dashedPlace, Self.dashedTarget),
            (types.contains { isTest($0.target) }, Self.testTarget),
            (names.joined().contains { Array($0.utf8) != Self.nfcBytes($0) }, Self.nfdFileName),
            (names.contains(where: Self.holdsOrderDisagreement), Self.nfcOrderDiffers),
            (usedImports.contains(.conditional), Self.conditionalImport),
            (types.contains { $0.parent != nil }, Self.nestedType),
            (types.contains(where: \.inExtension), Self.extensionNested),
            (types.contains(where: \.fileScoped), Self.fileScopedType),
            (locals.isEmpty == false, Self.localType),
            (Set(localNames).count < localNames.count, Self.sharedLocal),
            (placed.contains { $0.form == .signature && givesEdge($0, held: held) }, Self.localSignature),
            (groups.contains { $0.module < targetCount }, Self.groupType),
            (groups.contains { $0.module < targetCount && $0.nested }, Self.groupNested),
            (groups.contains { $0.module < targetCount && $0.external }, Self.groupExternal),
            (holdsGroupInTwoFiles, Self.groupTwoFiles),
            (kept.contains { Self.target(of: $0.source) != Self.target(of: $0.target) }, Self.crossTarget),
            (cycles.contains { $0.count == Self.pairCycle }, Self.twoCycle),
            (cycles.contains { $0.count > Self.pairCycle }, Self.longCycle),
            (Set(cycles.map(\.count)).count < cycles.count, Self.sameSizeCycles),
            (holdsTwinOfAnotherKind(held), Self.twinType),
            (holdsShadowedUse(held), Self.platformSpelled)
        ]
        found.formUnion(checks.filter(\.0).map(\.1))
        return found.sorted()
    }

    /// The extra imports of the files the package holds.
    var usedImports: [Imports] {
        (0..<targetCount).flatMap { target in
            (0..<fileCounts[target]).map { imports[target * Self.fileNames.count + $0] }
        }
    }

    /// Whether two group extensions of one held target extend one type,
    /// as written (SwiftCodeMetrics keys a group by the module and the
    /// resolved extended type, M7b design §3.3), from two of its files.
    var holdsGroupInTwoFiles: Bool {
        let placed = groups.filter { $0.module < targetCount }
        return placed.indices.contains { first in
            placed.indices.dropFirst(first + 1).contains { second in
                let one = placed[first]
                let other = placed[second]
                let files = fileCounts[one.module]
                return one.module == other.module && one.extendedType == other.extendedType
                    && one.file % files != other.file % files
            }
        }
    }

    /// The UTF-8 bytes of `name`'s NFC, by Foundation's canonical
    /// composition, not SwiftStats' `NFC`, which the properties check
    /// (Foundation's misses Hangul syllables with a final jamo and some
    /// Unicode 16 letters, and no file name here holds one).
    static func nfcBytes(_ name: String) -> [UInt8] {
        Array(name.precomposedStringWithCanonicalMapping.utf8)
    }

    /// Whether two of `names` order one way by their raw UTF-8 bytes and
    /// the other by their NFC's.
    static func holdsOrderDisagreement(_ names: [String]) -> Bool {
        names.indices.contains { first in
            names.indices.dropFirst(first + 1).contains { second in
                Array(names[first].utf8).lexicographicallyPrecedes(Array(names[second].utf8))
                    != nfcBytes(names[first]).lexicographicallyPrecedes(nfcBytes(names[second]))
            }
        }
    }

    /// What the census counts for a held type of `kind`.
    static func label(_ kind: Kind) -> String {
        "a type of kind \(kind.rawValue)"
    }

    /// What it counts for a kept reference of `form`.
    static func label(_ form: Form) -> String {
        "a reference of form \(form.rawValue)"
    }

    /// Whether `type` may be declared again: top level, not `private`.
    static func isTwinnable(_ type: Resolved) -> Bool {
        type.parent == nil && type.fileScoped == false
    }

    /// Whether a held top-level slot that isn't `private` is declared
    /// again with another kind than its own, so its merged kind shows the
    /// walk's order: a twin that `spansNFDPair`'s assumed bound gives its
    /// type's own kind is no such twin.
    func holdsTwinOfAnotherKind(_ held: [Int: Resolved]) -> Bool {
        twins.contains { twin in
            held[twin.place].map { Self.isTwinnable($0) && twinDeclaration(twin, of: $0).kind != $0.kind } ?? false
        }
    }

    /// Whether the `Shadow`'s use is placed and its module declares
    /// `platformName` where the plain name would reach it (Spec §7.3 step
    /// 3): the use's slot is held, outside the shadowed slot's family (a
    /// family's own references are no edges, Spec §9.4); the shadowed slot
    /// is held and, in a `private` family, declared in the use's file
    /// (SwiftCodeMetrics resolves a `private` type only there); and it is
    /// top level, or nested in a class of the in-module superclass chain
    /// of a type around the use, the use's slot or one enclosing it
    /// (SwiftCodeMetrics' `SymbolTable.chainType` looks through each).
    func holdsShadowedUse(_ held: [Int: Resolved]) -> Bool {
        guard let shadowed = shadowedPlace.flatMap({ held[$0] }), let user = shadowUser.flatMap({ held[$0] }),
              user.root != shadowed.root, held[shadowed.root]?.fileScoped != true || shadowed.file == user.file else {
            return false
        }
        guard let parent = shadowed.parent else {
            return true
        }
        let around = sequence(first: user) { $0.parent.flatMap { held[$0] } }
        return around.contains { superclasses(of: $0, held: held).contains(parent) }
    }

    /// The in-module superclass chain of the held `type`, nearest first,
    /// as SwiftCodeMetrics reads it (Spec §7.3, `SymbolTable.superclasses`):
    /// while a type's merged kind is class, its first inheritance entry
    /// (its first kept `inherit` reference) names a held class of its own
    /// target, seen from its file; a class met again ends the chain.
    func superclasses(of type: Resolved, held: [Int: Resolved]) -> [Int] {
        let inherits = keptReferences.map(\.reference).filter { $0.form == .inherit }
        var chain: [Int] = []
        var current = type
        while mergedKind(of: current) == .classType,
              let first = inherits.first(where: { $0.source == current.place }),
              let parent = held[first.target], parent.target == current.target,
              held[parent.root]?.fileScoped != true || parent.file == current.file,
              mergedKind(of: parent) == .classType,
              parent.place != type.place, chain.contains(parent.place) == false {
            chain.append(parent.place)
            current = parent
        }
        return chain
    }

    /// The kind SwiftCodeMetrics merges `type`'s declarations to: the
    /// first one's in the walk's order (files in NFC order, M7b design
    /// §1.3; a twin follows the declarations of its file), so a twin in
    /// an earlier file gives its own kind.
    func mergedKind(of type: Resolved) -> Kind {
        guard Self.isTwinnable(type) else {
            return type.kind
        }
        let names = fileNames(of: type.target)
        let precedes = { (first: Int, second: Int) in
            Self.nfcBytes(names[first]).lexicographicallyPrecedes(Self.nfcBytes(names[second]))
        }
        let earlier = twins
            .filter { $0.place == type.place }
            .map { twinDeclaration($0, of: type) }
            .filter { precedes($0.file, type.file) }
        return earlier.min { precedes($0.file, $1.file) }?.kind ?? type.kind
    }

    /// Whether the placed `local`'s member gives an edge from it: its
    /// target is held, in the local's placed target (SwiftCodeMetrics'
    /// edges never cross a module), outside its host's nesting family
    /// (a family's own references are no edges, Spec §9.4; M7b design
    /// §6.3 rule 12), and, when in a `private` family, in the local's own
    /// file (SwiftCodeMetrics resolves a `private` type only there).
    func givesEdge(_ local: Local, held: [Int: Resolved]) -> Bool {
        guard let target = held[local.target], target.target == placedTarget(of: local, held: held) else {
            return false
        }
        let host = held[local.host].flatMap { $0.kind == .protocolType ? nil : $0 }
        guard host?.root != target.root else {
            return false
        }
        return held[target.root]?.fileScoped != true || target.file == (host?.file ?? 0)
    }
}
