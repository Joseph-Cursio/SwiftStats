//
//  IndexCarryBase+Edits.swift
//  SwiftStatsCoreTests
//
//  What the index catalogue's perturbations put in place of H's or S's
//  fields (design §5.1), and the edits they make with them: the files,
//  keys, families, rules and runs they name, a run with other options,
//  failed or skipped, H's index block with family references added,
//  `open()`'s USR changed or a file's hash left out, a finding saying
//  something else, a record over another span, nested otherwise or edited
//  otherwise, a type added or measured again, and a file
//  scanned, changed or counted again (`IndexCarryBase+Apply.swift`
//  applies them).
//

import Foundation
@testable import SwiftStatsCore

extension IndexCarryBase {
    /// The file `fileAdded` scans.
    static let newFile = "Sources/Lib/New.swift"
    /// The file `recordRefiled` moves a record to, `typeFileChanged` the
    /// type owning one, and `typeRefiled` the type `Hidden`.
    static let otherFile = "Sources/Lib/Other.swift"
    /// The type `typeChanged` gives a record.
    static let otherType = "Crate"
    /// The family `familyGone` names.
    static let vanishedFamily = "Lib::func vanished()"
    /// The family `typeFamilyGone` names: before `vanishedFamily`.
    static let absentFamily = "Lib::func absent()"
    /// The family `fromFamilyGone`'s reference comes from: between
    /// `absentFamily` and `vanishedFamily`.
    static let departedFamily = "Lib::func departed()"
    /// The key of the production record `recordAdded` adds: before every
    /// key of H's.
    static let addedKey = "Lib::AAA::func a() -> Int"
    /// The key of the production record `lateRecordAdded` adds: after
    /// `addedKey`.
    static let lateKey = "Lib::func zz() -> Int"
    /// The key of the test-target record `testRecordAdded` adds.
    static let testAddedKey = "LibTests::func testExtra()"
    /// The key each adding perturbation adds.
    static let addedKeys: [CarryGen.IndexPerturbation: String] = [
        .recordAdded: addedKey, .lateRecordAdded: lateKey, .testRecordAdded: testAddedKey
    ]
    /// The name of the record each adding perturbation adds.
    static let addedNames: [CarryGen.IndexPerturbation: String] = [
        .recordAdded: "a", .lateRecordAdded: "zz", .testRecordAdded: "testExtra"
    ]
    /// The type `typeAdded` adds.
    static let extraType = "Extra"
    /// The type `typeAddedEarlier` adds: after `extraType` by name, in a
    /// file before its.
    static let zebraType = "Zebra"
    /// The rule text a rule perturbation gives H.
    static let olderRule = "an older rule"
    /// The `reader:` option `readerOptionChanged` gives H's index.
    static let otherReader = "another reader"
    /// The USR `heldUSRChanged` gives `open()`.
    static let otherUSR = "s:3Lib5otherSiyF"
    /// The message `heldFindingChanged` gives H's `swiftc` finding.
    static let otherMessage = "result unused, said another way"
    /// The hash `otherChanges` gives S's changes.
    static let otherHash = "bbb"
    /// The hash `treeFlipped` gives S's changes on a clean base.
    static let flippedHash = "flip"
    /// The lines between a copied record and the record it copies.
    static let copyGap = 2
    /// The lines between `Box`'s start and the type `typeAdded` adds.
    static let extraLine = 9
    /// The lines between `Box`'s start and the type `typeAddedEarlier`
    /// adds, below it in its file.
    static let zebraLine = 12
    /// Why a held-side command's reader failed, as the store reads it.
    static let noStore = "the build wrote no index store"
    /// Why a held-side command skipped each reader, as a scan skips it
    /// (`ToolResolution`): the index disabled, outskirts not installed.
    static let skipReasons = [
        IndexAdapter.name: "disabled by collectors.\(IndexAdapter.name).enabled",
        PeripheryAdapter.name: "`\(PeripheryAdapter.executableName)` not found on PATH; "
            + "set collectors.\(PeripheryAdapter.name).path"
    ]
    /// The own build `ownBuildFailed` gives S: asked for, and failed.
    static let failedRun = IndexCarrySamples.ended(
        BuildAdapter.name,
        .failed,
        reason: "swift build exited 1",
        options: [],
        milliseconds: 0
    )
    /// The own build `ownBuildSkipped` gives S: asked for, and skipped, as
    /// a build whose tool can't be found is.
    static let skippedRun = IndexCarrySamples.ended(
        BuildAdapter.name,
        .skipped,
        reason: "`swift` not found on PATH; set collectors.\(BuildAdapter.name).path",
        options: [],
        milliseconds: 0
    )
    /// The own build `ownBuildBackfill` gives S: skipped by a backfill
    /// without tools, which didn't ask for it.
    static let backfillRun = IndexCarrySamples.ended(
        BuildAdapter.name,
        .skipped,
        reason: SnapshotWorkspace.backfillToolSkipReason,
        options: [],
        milliseconds: 0
    )
    /// The finding `scanFindingAdded` gives S: one of a tool outside the
    /// T1 group.
    static let lintFinding = Finding(
        tool: "swiftlint",
        rule: "line_length",
        category: "style",
        kind: .defect,
        severity: "warning",
        message: "Line should be 120 characters or less",
        symbol: nil,
        locations: [
            FindingLocation(file: moreFile, line: 1, column: 1, attachedTo: .file, owner: nil)
        ]
    )

    /// `options` with each option starting `lead` given `value` after it.
    static func replacing(_ lead: String, in options: [String], with value: String) -> [String] {
        options.map { $0.hasPrefix(lead) ? lead + value : $0 }
    }

    /// `old` with `options`, failed with `noStore` when `failed`, the rest
    /// kept; else, when `skipped`, skipped as a scan skips a reader
    /// (`AdapterResult.skipped`: its skip reason, no version, identity or
    /// options, no time).
    static func run(_ old: CollectorRunInfo, options: [String], failed: Bool, skipped: Bool) -> CollectorRunInfo {
        guard failed || skipped == false else {
            return CollectorRunInfo(
                name: old.name,
                state: .skipped,
                reason: skipReasons[old.name],
                version: nil,
                identity: nil,
                identityLabel: nil,
                options: [],
                durationMilliseconds: 0
            )
        }
        return CollectorRunInfo(
            name: old.name,
            state: failed ? .failed : old.state,
            reason: failed ? noStore : old.reason,
            version: old.version,
            identity: old.identity,
            identityLabel: old.identityLabel,
            options: options,
            durationMilliseconds: old.durationMilliseconds
        )
    }

    /// `index` with `references`, in order of family, and `typeReferences`
    /// added to its family references, its first record given `otherUSR` when `usrChanged`, and
    /// `shapesFile`'s hash left out when `hashMissing`.
    static func edited(
        _ index: IndexReport,
        references: [IndexFamilyReference],
        typeReferences: [IndexFamilyTypeReference],
        usrChanged: Bool,
        hashMissing: Bool
    ) -> IndexReport {
        let records = index.records.enumerated().map { offset, record in
            guard usrChanged, offset == 0 else {
                return record
            }
            return IndexRecordUSR(
                key: record.key,
                usr: otherUSR,
                usrAccessor: record.usrAccessor,
                reason: record.reason,
                coupling: record.coupling
            )
        }
        return IndexReport(
            store: index.store,
            libraryModules: index.libraryModules,
            records: records,
            definitions: index.definitions,
            disagreements: index.disagreements,
            withoutRecord: index.withoutRecord,
            collisions: index.collisions,
            moduleEdges: index.moduleEdges,
            types: index.types,
            familyReferences: index.familyReferences
                + references.sorted { ($0.fromFamily, $0.toFamily) < ($1.fromFamily, $1.toFamily) },
            familyTypeReferences: index.familyTypeReferences + typeReferences,
            files: index.files.map { file in
                hashMissing && file.path == shapesFile ? IndexFileHash(path: file.path, sha256: nil) : file
            },
            edgeLists: index.edgeLists
        )
    }

    /// `finding` saying `message`.
    static func saying(_ message: String, _ finding: Finding) -> Finding {
        Finding(
            tool: finding.tool,
            rule: finding.rule,
            category: finding.category,
            kind: finding.kind,
            severity: finding.severity,
            message: message,
            symbol: finding.symbol,
            locations: finding.locations
        )
    }

    /// `record` over the span `perturbation` gives it: its start a column
    /// later (`recordColumn`), its end a line later (`recordResized`), or
    /// a line down.
    static func respanned(_ record: FunctionRecord, by perturbation: CarryGen.IndexPerturbation) -> FunctionRecord {
        var fields = CarryRecords.Fields(record)
        switch perturbation {
        case .recordColumn:
            let start = SourcePosition(line: record.range.start.line, column: record.range.start.column + 1)
            fields.range = SourceSpan(start: start, end: record.range.end)

        case .recordResized:
            return CarryRecords.ending(record, atLine: record.range.end.line + 1)

        default:
            fields.range = CarryRecords.shifted(record.range, lines: 1, columns: 0)
        }
        return fields.record
    }

    /// `record` as `perturbation`, which keeps its span, edits it: out of
    /// its family or into another, with other metrics, in another file, renamed, in
    /// another role, or owned by another type or by a type in another
    /// file.
    static func edited(_ record: FunctionRecord, by perturbation: CarryGen.IndexPerturbation) -> FunctionRecord {
        var fields = CarryRecords.Fields(record)
        switch perturbation {
        case .familyChanged, .peekNested:
            let parent = perturbation == .peekNested ? IndexCarryTarget.area.key : nil
            return nested(record, in: parent)

        case .metricsChanged:
            (fields.strippedLines, fields.bodyLines) = (record.strippedLines + 1, record.bodyLines + 1)
            fields.bodyHash = "another body"

        case .recordRefiled:
            fields.file = otherFile

        case .recordRenamed:
            fields.key = CarryGen.renamed(record.key)

        case .roleChanged:
            fields.role = .production

        default:
            break
        }
        var edited = fields.record
        edited.typePath = perturbation == .typeChanged ? otherType : record.typePath
        edited.typeFile = perturbation == .typeFileChanged ? otherFile : record.typeFile
        return edited
    }

    /// `record` nested in the record keyed `parent`, so in its family, or
    /// with no parent in nothing, so its own family's root.
    static func nested(_ record: FunctionRecord, in parent: String?) -> FunctionRecord {
        var rebuilt = FunctionRecord(
            key: record.key,
            module: record.module,
            kind: record.kind,
            name: record.name,
            accessorKind: record.accessorKind,
            file: record.file,
            range: record.range,
            strippedLines: record.strippedLines,
            bodyLines: record.bodyLines,
            parameterCount: record.parameterCount,
            isDocumented: record.isDocumented,
            isAsync: record.isAsync,
            bodyHash: record.bodyHash,
            parentKey: parent,
            ifConfig: record.ifConfig,
            role: record.role,
            access: record.access
        )
        rebuilt.complexity = record.complexity
        rebuilt.coupling = record.coupling
        rebuilt.typePath = record.typePath
        rebuilt.typeFile = record.typeFile
        rebuilt.effect = record.effect
        return rebuilt
    }

    /// The type `perturbation` adds: `template` named `extraType`, in
    /// `moreFile`, below its free functions (`typeAdded`), or named
    /// `zebraType` in `libFile`, below `Box` (`typeAddedEarlier`).
    static func extra(copying template: TypeRecord, by perturbation: CarryGen.IndexPerturbation) -> TypeRecord {
        let isZebra = perturbation == .typeAddedEarlier
        return TypeRecord(
            module: template.module,
            kind: template.kind,
            name: isZebra ? zebraType : extraType,
            file: isZebra ? libFile : moreFile,
            range: CarryRecords.shifted(template.range, lines: isZebra ? zebraLine : extraLine, columns: 0),
            strippedLines: template.strippedLines,
            memberCount: template.memberCount,
            isLocal: template.isLocal,
            ifConfig: template.ifConfig,
            conformances: template.conformances
        )
    }

    /// `type` with one member more and a conformance more, over the same
    /// span.
    static func measuredAgain(_ type: TypeRecord) -> TypeRecord {
        TypeRecord(
            module: type.module,
            kind: type.kind,
            name: type.name,
            file: type.file,
            range: type.range,
            strippedLines: type.strippedLines + 1,
            memberCount: type.memberCount + 1,
            isLocal: type.isLocal,
            ifConfig: type.ifConfig,
            conformances: type.conformances + ["Sendable"]
        )
    }

    /// `type` in `otherFile`, over the same span, everything else kept.
    static func refiled(_ type: TypeRecord) -> TypeRecord {
        TypeRecord(
            module: type.module,
            kind: type.kind,
            name: type.name,
            file: otherFile,
            range: type.range,
            strippedLines: type.strippedLines,
            memberCount: type.memberCount,
            isLocal: type.isLocal,
            ifConfig: type.ifConfig,
            conformances: type.conformances
        )
    }

    /// The file `path` scans, holding a line, hashed by its path.
    static func scanned(_ path: String) -> FileRecord {
        FileRecord(
            path: path,
            module: "Lib",
            lines: 1,
            strippedLines: 1,
            generated: false,
            sha256: ContentHash.sha256(Data(path.utf8))
        )
    }

    /// `file` with other bytes when `bytes`, else with a line more over the
    /// same bytes.
    static func changed(_ file: FileRecord, bytes: Bool) -> FileRecord {
        FileRecord(
            path: file.path,
            module: file.module,
            lines: bytes ? file.lines : file.lines + 1,
            strippedLines: bytes ? file.strippedLines : file.strippedLines + 1,
            generated: file.generated,
            sha256: bytes ? ContentHash.sha256(Data((file.sha256 + " changed").utf8)) : file.sha256
        )
    }
}
