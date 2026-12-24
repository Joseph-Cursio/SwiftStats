//
//  CrossCheckSamples.swift
//  SwiftStatsCoreTests
//
//  Hand-built cross-check facts (M7b, design §9.2 `CrossCheckTests`): a
//  package of two production targets (`Core`, `Ext`), a plugin (`Plug`) and
//  a test target (`CoreTests`), an `index` run with this build's `edges:`
//  rule, one type on both sides with no edge (so the index holds rows), and
//  helpers for the syntax types, edges, index rows and `typeEdge`
//  rows each rule's test adds. Types sit in no file unless a test says so,
//  and each syntax type's primary record is at line 1 of `<path>.swift`.
//

@testable import SwiftStatsCore

/// Hand-built cross-check facts.
enum CrossCheckSamples {
    /// An `index` run with this build's `edges:` rule.
    static let ranIndex = CollectorStatus(
        name: IndexAdapter.name,
        state: .ran,
        version: "fixture",
        reason: nil,
        options: ["edges: " + TypeEdges.rule]
    )

    /// The package's targets: `Core` and `Ext` production, `Plug` a plugin,
    /// `CoreTests` a test target.
    static let targets = [
        CrossCheckFacts.Target(name: "Core", isTest: false, isPlugin: false),
        CrossCheckFacts.Target(name: "CoreTests", isTest: true, isPlugin: false),
        CrossCheckFacts.Target(name: "Ext", isTest: false, isPlugin: false),
        CrossCheckFacts.Target(name: "Plug", isTest: false, isPlugin: true)
    ]

    /// Where an owner row's first reference is, in its source's file.
    static let ownerPlace = (line: 7, column: 3)
    /// Where a container row's first reference is, in `Free.swift`.
    static let containerPlace = (line: 2, column: 1)
    /// The column a type record ends at, on its last line.
    static let recordEndColumn = 2

    /// A plain type mention by an owner in its own target: no rule 6–28
    /// explains an index-only edge with this mask, unless a local type of
    /// its owner names its target (rule 13).
    static let plainMention: TypeEdgeMask = [.edge, .sameTarget, .ownerTarget, .typeMention, .sitePlain]

    /// The package's facts, compared: one type, `Core.Anchor`, on both
    /// sides with no edge, so the index holds a production type; no edge
    /// or pair; and every target's module values 0, as the index side
    /// derives them.
    static func facts() -> CrossCheckFacts {
        var facts = CrossCheckFacts()
        facts.indexRun = ranIndex
        facts.targets = targets
        facts.addBoth(nominal("Core", "Anchor"))
        for target in targets {
            facts.moduleValues[target.name] = values(ceAll: 0, cePackage: 0, caDirect: 0, caTests: 0)
        }
        return facts
    }

    /// A type record, not an extension, of `name` in `module`, over
    /// `lines` of `file` from column 1, under an `#if` when `ifConfig`. The
    /// type isn't local.
    static func record(
        _ module: String,
        _ name: String,
        file: String,
        lines: ClosedRange<Int>,
        ifConfig: Bool
    ) -> CrossCheckFacts.TypeRecord {
        record(of: nominal(module, name), file: file, lines: lines, ifConfig: ifConfig)
    }

    /// `identity`'s type record, over `lines` of `file` from column 1,
    /// under an `#if` when `ifConfig`, and local when `identity` is: a
    /// local type finds only local records, any other type none of them.
    static func record(
        of identity: SyntaxTypeIdentity,
        file: String,
        lines: ClosedRange<Int>,
        ifConfig: Bool
    ) -> CrossCheckFacts.TypeRecord {
        CrossCheckFacts.TypeRecord(
            module: identity.module,
            name: identity.typePath,
            file: file,
            isExtension: false,
            isLocal: identity.localTo.isEmpty == false,
            range: SourceSpan(
                start: SourcePosition(line: lines.lowerBound, column: 1),
                end: SourcePosition(line: lines.upperBound, column: recordEndColumn)
            ),
            hasIfConfig: ifConfig
        )
    }

    /// The nominal identity `path` of `module`, not file-scoped.
    static func nominal(_ module: String, _ path: String) -> SyntaxTypeIdentity {
        SyntaxTypeIdentity(module: module, typePath: path, typeFile: "", kindClass: .nominal, localTo: "")
    }

    /// The file-scoped (private or fileprivate) nominal identity `path` of
    /// `module`, in `file`.
    static func fileScoped(_ module: String, _ path: String, file: String) -> SyntaxTypeIdentity {
        SyntaxTypeIdentity(module: module, typePath: path, typeFile: file, kindClass: .nominal, localTo: "")
    }

    /// The identity of a type `path` of `module` declared in the function
    /// record `record`.
    static func local(_ module: String, _ path: String, in record: String) -> SyntaxTypeIdentity {
        SyntaxTypeIdentity(module: module, typePath: path, typeFile: "", kindClass: .nominal, localTo: record)
    }

    /// The extension group of `path` in `module`.
    static func group(_ module: String, _ path: String) -> SyntaxTypeIdentity {
        SyntaxTypeIdentity(module: module, typePath: path, typeFile: "", kindClass: .group, localTo: "")
    }

    /// The cross-check key of `identity`.
    static func key(_ identity: SyntaxTypeIdentity) -> CrossCheckKey {
        CrossCheckKey(identity)
    }

    /// The syntax type `identity`, its primary record at line 1 of
    /// `<path>.swift`; a test type when its target is `CoreTests`.
    static func syntaxType(_ identity: SyntaxTypeIdentity) -> CrossCheckFacts.SyntaxType {
        CrossCheckFacts.SyntaxType(
            identity: identity,
            isTest: identity.module == "CoreTests",
            file: identity.typePath + ".swift",
            line: 1
        )
    }

    /// A stored syntax edge with `kinds`, one credited reference and no
    /// position.
    static func edge(
        _ source: SyntaxTypeIdentity,
        _ target: SyntaxTypeIdentity,
        kinds: [String],
        aliasOnly: Bool
    ) -> CrossCheckFacts.SyntaxEdge {
        CrossCheckFacts.SyntaxEdge(
            source: source,
            target: target,
            kinds: kinds,
            targetClass: "concrete",
            aliasOnly: aliasOnly,
            references: 1,
            conditionalReferences: 0,
            file: nil,
            line: nil
        )
    }

    /// A stored property edge from `source` to `target`.
    static func edge(_ source: SyntaxTypeIdentity, _ target: SyntaxTypeIdentity) -> CrossCheckFacts.SyntaxEdge {
        edge(source, target, kinds: ["stored_property"], aliasOnly: false)
    }

    /// The `typeIndex` row of `identity` under `usr`, in index cycle
    /// `cycle`.
    static func indexType(_ identity: SyntaxTypeIdentity, usr: String, cycle: Int?) -> IndexTypeRow {
        IndexTypeRow(
            module: identity.module,
            typePath: identity.typePath,
            typeFile: identity.typeFile.isEmpty ? nil : identity.typeFile,
            usr: usr,
            referrersSameModule: 0,
            referrersOtherModules: 0,
            referrersTests: 0,
            cycle: cycle
        )
    }

    /// A `typeEdge` row from the owner `source` to `target` with `mask`,
    /// its first reference at line 7, column 3 of `<source path>.swift`.
    static func row(
        _ source: SyntaxTypeIdentity,
        _ target: SyntaxTypeIdentity,
        mask: TypeEdgeMask
    ) -> CrossCheckFacts.TypeEdge {
        CrossCheckFacts.TypeEdge(
            target: key(target),
            source: key(source),
            container: nil,
            mask: mask,
            file: source.typePath + ".swift",
            line: ownerPlace.line,
            column: ownerPlace.column
        )
    }

    /// A `typeEdge` row from the container `description` to `target` with
    /// `mask`.
    static func containerRow(
        _ description: String,
        _ target: SyntaxTypeIdentity,
        mask: TypeEdgeMask
    ) -> CrossCheckFacts.TypeEdge {
        CrossCheckFacts.TypeEdge(
            target: key(target),
            source: nil,
            container: description,
            mask: mask,
            file: "Free.swift",
            line: containerPlace.line,
            column: containerPlace.column
        )
    }

    /// A syntax import pair from `source` to `target` with `facts`
    /// import facts, `conditional` of them conditional.
    static func pair(_ source: String, _ target: String, facts: Int, conditional: Int) -> SyntaxModuleEdge {
        SyntaxModuleEdge(
            fromModule: source,
            toModule: target,
            facts: facts,
            conditionalFacts: conditional,
            exportedFacts: 0,
            conditions: conditional > 0 ? ["canImport(\(target))"] : [],
            files: 1
        )
    }

    /// Module values with the counts given, the re-export counts equal to
    /// them and instability computed as SwiftCodeMetrics does.
    static func values(ceAll: Int, cePackage: Int, caDirect: Int, caTests: Int) -> SyntaxModuleValues {
        let total = caDirect + cePackage
        return SyntaxModuleValues(
            ceAll: ceAll,
            cePackage: cePackage,
            ceWithReexports: ceAll,
            caDirect: caDirect,
            caWithReexports: caDirect,
            caTests: caTests,
            instability: total == 0 ? nil : Double(cePackage) / Double(total),
            importPairs: ceAll
        )
    }
}

extension CrossCheckFacts {
    /// Adds the syntax type `identity`.
    mutating func addSyntax(_ identity: SyntaxTypeIdentity) {
        syntaxTypes.append(CrossCheckSamples.syntaxType(identity))
    }

    /// Adds `identity` on both sides: a syntax type and one `typeIndex` row
    /// under the USR `s:<module>.<path>`.
    mutating func addBoth(_ identity: SyntaxTypeIdentity) {
        addSyntax(identity)
        addIndex(identity, cycle: nil)
    }

    /// Adds a `typeIndex` row of `identity` under the USR
    /// `s:<module>.<path>`, in index cycle `cycle`.
    mutating func addIndex(_ identity: SyntaxTypeIdentity, cycle: Int?) {
        let usr = "s:\(identity.module).\(identity.typePath)"
        indexTypes.append(CrossCheckSamples.indexType(identity, usr: usr, cycle: cycle))
    }

    /// Adds the edge `source` → `target` on both sides: a stored property
    /// edge and a plain type-mention row.
    mutating func addBothEdge(_ source: SyntaxTypeIdentity, _ target: SyntaxTypeIdentity) {
        syntaxEdges.append(CrossCheckSamples.edge(source, target))
        typeEdges.append(CrossCheckSamples.row(source, target, mask: CrossCheckSamples.plainMention))
    }
}
