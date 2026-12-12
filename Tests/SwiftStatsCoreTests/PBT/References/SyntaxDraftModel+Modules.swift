//
//  SyntaxDraftModel+Modules.swift
//  SwiftStatsCoreTests
//
//  The per-module values and import pairs a drafted package should give
//  (M7b PBT round 2, R2.3 `valuesFollowTheDraftsEdges`, its module half),
//  written from the words of the SwiftCodeMetrics Spec §10.1 (import
//  facts: one per `import` declaration, the enclosing `#if` condition
//  kept), §10.2 (`ceAll`, `cePackage`, `ceWithReexports`, `ca`,
//  `caWithReexports`, `caTests`, `instability`), §2.5 (test modules: left
//  out of `ca`, counted in `caTests`) and §2.6 (every clause is read;
//  each import keeps its condition), and of the M7b design §1.2 (C99
//  names in, target names out), §1.3 (the targets' order) and §2.5 (module
//  values; import edges deduplicated by (from, to) with `facts`,
//  `conditionalFacts`, `exportedFacts`, `conditions` and `files`), over the
//  draft's own decisions (`SyntaxModuleDraft`, `+Text`) and the targets its
//  rendering has each target name (`SyntaxModuleRendering.named`). Written
//  apart from the product's module mapper and name map, which its author
//  did not read, but for one case: the `implicit` import's fact, one
//  `_Concurrency` fact per declaration as Spec §10.1 gives every import,
//  was added with the generator's `implicit` import (for R2.3) by R2.3's
//  implementer, who had read `ModuleCouplingMapper`. The `ceAll` exclusion
//  it meets, `implicitModules` (§10.2's list), is the first author's; the
//  case's self-test is `SyntaxDraftModuleModelTests.implicitDraftModules`.
//  Orders share only the repository's normaliser, through `+Types`'
//  `nfcBytes` and `codePointPrecedes`.
//
//  - Every file of a target imports, by C99 name, each other target its
//    rendering names (one declaration a file, outside any `#if`), then its
//    drawn extra import: `_Concurrency`, `Foundation`, or `Darwin` under
//    `#if canImport(Darwin)`, whose condition text is `canImport(Darwin)`
//    (Spec §10.1 keeps `IfConfigClauseSyntax.condition`, the expression
//    after `#if`). `_Concurrency` is an implicit module, a pair like any
//    other but left out of `ceAll` (§10.2). No draft text writes
//    `@_exported`, a self-import, `Swift` or `_StringProcessing`, and a
//    `Swift.<Name>` spelling is no import (§10.1 reads `ImportDeclSyntax`
//    only).
//  - A pair is (from, to): from is the importing target's name; to is the
//    imported target's name when the name is a C99 name of one of the
//    package's targets, else the module as imported (design §1.2). Its
//    `facts` are its import declarations, `conditionalFacts` those under a
//    condition, `exportedFacts` 0, `conditions` the distinct condition texts
//    by `NFC.precedes`, and `files` the distinct importing files (§2.5).
//    Pairs are listed by from, then to, each by NFC bytes with code point
//    order breaking a tie (the card's "(NFC.precedes, code point) order").
//  - `ceAll` counts the distinct modules a target imports, less itself,
//    `Swift`, `_Concurrency` and `_StringProcessing`; a conditional import
//    counts (Spec §2.6: every clause is read). `cePackage` is the part that
//    are the package's targets, every one of which is scanned (design
//    §1.3). With no `@_exported`, `ceWithReexports` is `cePackage` and
//    `caWithReexports` is `caDirect`. `caDirect` and `caTests` count the
//    non-test and test targets whose `cePackage` holds the target.
//    `instability` is `Double(cePackage) / Double(caDirect + cePackage)`,
//    nil when both are 0, so its bit pattern is decided.
//  - `importPairs` is named by the design's roll-ups (§8.3) and defined by
//    none of these sections: *unspecified*. The model's reading, kept for
//    the bring-up, is the number of pairs from the target.
//  - Unresolved extensions (design §2.5, Spec §2.2: `extension A.B` where
//    `A` resolves to a module type with no nested `B`): none, so the
//    stored list is specified empty. Every extension head a draft writes
//    is a group's `Array`, `String` or `Double`, which no slot is named
//    (slots are `A0`...`G4`, or `Bool`), or the dotted path of a held slot
//    of the head's own target (a parent's extension, a conformance, an
//    extension member, a protocol's method, the `Shadow` user's block),
//    each of whose parts the target declares nested in the one before.
//    A head through a `private` family from another file gives none
//    either way: its `A` resolves to no module type there, and were it
//    to, its `B` is nested in it. The self-test reads every head from the
//    text (`SyntaxDraftExtensionHeads`); the r2p1-11 bring-up stored 0 in
//    16,000 drafts.
//

/// The model's module values and import pairs.
extension SyntaxDraftModel {
    /// A count the cited sections decide, or don't.
    enum CountClause: Hashable, Sendable, CustomStringConvertible {
        /// Decided: exactly this.
        case specified(Int)
        /// Not decided: a property checks presence only. `reading` is the
        /// model's reading, for the bring-up to compare.
        case unspecified(reading: Int)

        /// The clause, readable.
        var description: String {
            switch self {
            case let .specified(value):
                "\(value)"
            case let .unspecified(reading):
                "unspecified (reading \(reading))"
            }
        }

        /// Whether `value` meets the clause.
        func admits(_ value: Int) -> Bool {
            switch self {
            case let .specified(expected):
                expected == value
            case .unspecified:
                true
            }
        }
    }

    /// One import declaration of a rendered draft.
    private struct ImportFact {
        /// The importing target's place.
        let target: Int
        /// The imported module as `to` names it (design §1.2).
        let module: String
        /// The importing file's place among the target's files.
        let file: Int
        /// The enclosing `#if` condition's text, if any.
        let condition: String?
    }

    /// A pair's key: importing target name, imported module.
    private struct PairKey: Hashable {
        /// The importing target's name.
        let importer: String
        /// The imported module.
        let imported: String
    }

    /// One import pair (design §2.5's `syntaxModuleEdge`).
    struct ImportPair: Hashable, Sendable, CustomStringConvertible {
        /// The importing target's name (design §2.5's `from`).
        let importer: String
        /// The imported target's name, or the module as imported (`to`).
        let imported: String
        /// Its import declarations.
        let facts: Int
        /// Those under a `#if` condition.
        let conditionalFacts: Int
        /// Those marked `@_exported`.
        let exportedFacts: Int
        /// The distinct condition texts, by `NFC.precedes`.
        let conditions: [String]
        /// The distinct importing files.
        let files: Int

        /// The pair, readable.
        var description: String {
            "\(importer) -> \(imported): facts \(facts), conditional \(conditionalFacts), exported \(exportedFacts), "
                + "conditions \(conditions), files \(files)"
        }
    }

    /// One target's module values (Spec §10.2, design §2.5).
    struct ModuleValues: Hashable, Sendable, CustomStringConvertible {
        /// The target's name.
        let module: String
        /// Whether it is a test target.
        let isTest: Bool
        /// Distinct imported modules, less itself and the implicit ones.
        let ceAll: Int
        /// Those that are the package's targets.
        let cePackage: Int
        /// `cePackage` plus targets re-exported from it.
        let ceWithReexports: Int
        /// Non-test targets importing it.
        let caDirect: Int
        /// Non-test targets importing it, or a target re-exporting it.
        let caWithReexports: Int
        /// Test targets importing it.
        let caTests: Int
        /// `cePackage / (caDirect + cePackage)`; nil when both are 0.
        let instability: Double?
        /// Its import pairs' number: *unspecified*; the reading is the
        /// pairs from the target.
        let importPairs: CountClause

        /// `instability`'s bit pattern, which a property compares.
        var instabilityBits: UInt64? {
            instability?.bitPattern
        }

        /// The values, readable.
        var description: String {
            let test = isTest ? " [test]" : ""
            let ratio = instability.map { "\($0) (bits \($0.bitPattern))" } ?? "nil"
            return "\(module)\(test): ceAll \(ceAll), cePackage \(cePackage), ceWithReexports \(ceWithReexports), "
                + "caDirect \(caDirect), caWithReexports \(caWithReexports), caTests \(caTests), "
                + "instability \(ratio), importPairs \(importPairs)"
        }
    }

    /// One unresolved extension, as design §2.5 stores it.
    struct UnresolvedExtension: Hashable, Sendable {
        /// The extending target's name.
        let module: String
        /// The extended type as written.
        let extendedType: String
        /// The file holding the extension.
        let file: String
        /// The extension's line.
        let line: Int
    }

    /// A draft's module half: its pairs in listing order, each target's
    /// values, by target name in code point order (design §1.3's order;
    /// the stored values sit in roll-ups, so their order is not the
    /// model's to decide), and its unresolved extensions in listing order.
    struct ModuleModel: Sendable {
        /// The import pairs, by from, then to.
        let pairs: [ImportPair]
        /// Each target's values.
        let modules: [ModuleValues]
        /// The unresolved extensions: none on a draft (the header).
        let unresolvedExtensions: [UnresolvedExtension]
    }

    /// The condition text of a draft's only `#if` around an import.
    static let darwinCondition = "canImport(Darwin)"
    /// The modules `ceAll` leaves out beside the module itself (Spec
    /// §10.2).
    static let implicitModules = ["Swift", "_Concurrency", "_StringProcessing"]

    /// The module values and import pairs `draft` should give.
    static func modules(of draft: SyntaxModuleDraft) -> ModuleModel {
        let facts = importFacts(of: draft)
        let pairs = importPairs(of: facts)
        let names = (0..<draft.targetCount).map { SyntaxModuleDraft.targetNames[$0] }
        var packageImports: [String: Set<String>] = [:]
        var allImports: [String: Set<String>] = [:]
        for pair in pairs where pair.imported != pair.importer && implicitModules.contains(pair.imported) == false {
            allImports[pair.importer, default: []].insert(pair.imported)
            if names.contains(pair.imported) {
                packageImports[pair.importer, default: []].insert(pair.imported)
            }
        }
        let values = (0..<draft.targetCount).map { target in
            let name = names[target]
            let importers = (0..<draft.targetCount).filter { packageImports[names[$0]]?.contains(name) == true }
            let caDirect = importers.filter { draft.isTest($0) == false }.count
            let cePackage = packageImports[name]?.count ?? 0
            let total = caDirect + cePackage
            return ModuleValues(
                module: name,
                isTest: draft.isTest(target),
                ceAll: allImports[name]?.count ?? 0,
                cePackage: cePackage,
                ceWithReexports: cePackage,
                caDirect: caDirect,
                caWithReexports: caDirect,
                caTests: importers.count - caDirect,
                instability: total == 0 ? nil : Double(cePackage) / Double(total),
                importPairs: .unspecified(reading: pairs.filter { $0.importer == name }.count)
            )
        }
        return ModuleModel(
            pairs: pairs,
            modules: values.sorted { lhs, rhs in codePointPrecedes(lhs.module, rhs.module) },
            unresolvedExtensions: []
        )
    }

    /// Every import declaration of `draft`'s rendered files.
    private static func importFacts(of draft: SyntaxModuleDraft) -> [ImportFact] {
        var rendering = SyntaxModuleRendering(draft)
        rendering.place()
        var facts: [ImportFact] = []
        for target in 0..<draft.targetCount {
            let named = (rendering.named[target] ?? []).sorted()
            for file in 0..<draft.fileCounts[target] {
                for imported in named {
                    let module = imported < draft.targetCount
                        ? SyntaxModuleDraft.targetNames[imported]
                        : SyntaxModuleDraft.c99Names[imported]
                    facts.append(ImportFact(target: target, module: module, file: file, condition: nil))
                }
                switch draft.imports[target * SyntaxModuleDraft.fileNames.count + file] {
                case .conditional:
                    facts.append(ImportFact(target: target, module: "Darwin", file: file, condition: darwinCondition))
                case .foundation:
                    facts.append(ImportFact(target: target, module: "Foundation", file: file, condition: nil))
                case .implicit:
                    facts.append(ImportFact(target: target, module: "_Concurrency", file: file, condition: nil))
                case .bare:
                    break
                }
            }
        }
        return facts
    }

    /// `facts` deduplicated by (from, to), in listing order.
    private static func importPairs(of facts: [ImportFact]) -> [ImportPair] {
        let keyed = Dictionary(grouping: facts) { fact in
            PairKey(importer: SyntaxModuleDraft.targetNames[fact.target], imported: fact.module)
        }
        let pairs = keyed.map { key, members in
            let conditions = members.compactMap(\.condition).sorted(by: listPrecedes)
            let distinct = conditions.enumerated().compactMap { index, text in
                index > 0 && conditions[index - 1].unicodeScalars.elementsEqual(text.unicodeScalars) ? nil : text
            }
            return ImportPair(
                importer: key.importer,
                imported: key.imported,
                facts: members.count,
                conditionalFacts: conditions.count,
                exportedFacts: 0,
                conditions: distinct,
                files: Set(members.map(\.file)).count
            )
        }
        return pairs.sorted(by: pairPrecedes)
    }

    /// Whether `lhs` is listed before `rhs`: by importer (`from`), then
    /// imported module (`to`).
    static func pairPrecedes(_ lhs: ImportPair, _ rhs: ImportPair) -> Bool {
        guard lhs.importer.unicodeScalars.elementsEqual(rhs.importer.unicodeScalars) else {
            return listPrecedes(lhs.importer, rhs.importer)
        }
        return listPrecedes(lhs.imported, rhs.imported)
    }

    /// Whether `lhs` comes before `rhs` in a list that only lists: by the
    /// UTF-8 bytes of their NFC, code point order breaking a tie (the
    /// design's "Two orders").
    static func listPrecedes(_ lhs: String, _ rhs: String) -> Bool {
        let lhsBytes = nfcBytes(lhs)
        let rhsBytes = nfcBytes(rhs)
        guard lhsBytes == rhsBytes else {
            return lhsBytes.lexicographicallyPrecedes(rhsBytes)
        }
        return codePointPrecedes(lhs, rhs)
    }
}
