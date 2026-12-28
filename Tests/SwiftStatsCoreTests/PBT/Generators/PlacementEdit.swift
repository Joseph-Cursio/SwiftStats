//
//  PlacementEdit.swift
//  SwiftStatsCoreTests
//
//  Joined records for the placement of subscript parameters (M7b, design
//  §2.2), as decisions: one to three owners, each with up to four children
//  at different positions, their records listed in a drawn order. A child
//  may match a function of a small file walked once a test (`Base`), whose
//  eight functions have different parameter kinds, or its getter, which
//  has none; or a copy of that file whose module pass gave no coupling.
//
//  The shapes are synthetic. SwiftCodeMetrics gives a subscript's
//  parameters to one accessor, and no `func` owns an accessor that carries
//  any, so on a real scan the order of the accessors and the kind of their
//  owner decide nothing. The design states both, and here they do.
//

@testable import SwiftStatsCore
import Testing

/// Joined records around some owners, as decisions.
struct PlacementEdit: Sendable, CustomTestStringConvertible {
    /// A record whose parent is an owner.
    struct Child: Sendable {
        /// Whether it is an accessor, or else a nested `func`.
        let isAccessor: Bool
        /// Whether it joined a record.
        let isJoined: Bool
        /// Which of the base's functions that record is, nil for the
        /// getter.
        let function: Int?
        /// The line it starts on.
        let line: Int
        /// The column it starts at.
        let column: Int
    }

    /// A record that owns others.
    struct Owner: Sendable {
        /// What it declares.
        let kind: PlacementModel.OwnerKind
        /// Whether it joined a record of its own.
        let isJoined: Bool
        /// Whether its children's records are of a module with coupling.
        let isAnalysed: Bool
        /// Its children, in source order.
        let children: [Child]
    }

    /// The walk the matches point into.
    struct Base: Sendable {
        /// The walked file's module, then its copy without coupling.
        let syntax: PackageSyntax

        /// The file walked.
        init() {
            let inputs = SyntaxWalkHarness.single(PlacementEdit.source)
            let walked = inputs.walk(.serial, table: SyntaxWalkHarness.fixtureTable)
            let bare = walked.modules.map { module in
                ModuleSyntax(
                    module: "Bare",
                    c99: "Bare",
                    isTest: false,
                    files: module.files,
                    hasCoupling: false,
                    analysis: module.analysis
                )
            }
            syntax = PackageSyntax(modules: walked.modules + bare, package: walked.package, warnings: [])
        }
    }

    /// The parameters of the base's functions, each by its text in
    /// `FunctionBodyGen.parameterTexts`: no two give the same counts.
    static let functions: [[FunctionBodyDraft.ParameterText]] = [
        [],
        ["Int = 1"],
        ["Int...", "Int..."],
        ["inout Int", "inout Int", "inout Int"],
        ["() -> Void"],
        ["@escaping () -> Void"],
        ["Int = 1", "() -> Void", "() -> Void"],
        ["Int = 1", "Int = 1", "inout Int"]
    ]
    .map { texts in
        texts.flatMap { text in FunctionBodyGen.parameterTexts.filter { $0.text == text } }
    }

    /// The base's source: its functions in order, then a computed property,
    /// whose getter has no parameters.
    static let source = functions.enumerated().map(functionText).joined() + "var plain: Int { 1 }\n"

    /// The parameter kinds of each of the base's functions.
    static let kinds = functions.map { parameters in
        FunctionBodyModel.counts(of: .listed(parameters.map(\.parameter)))
    }

    /// The owners.
    let owners: [Owner]
    /// The place in the list of records of each record, the records
    /// counted owner by owner, each owner before its children.
    let places: [Int]

    /// Where each owner's record is counted.
    private var ownerNumbers: [Int] {
        owners.indices.map { number in
            owners[..<number].map { $0.children.count + 1 }.reduce(0, +)
        }
    }

    /// The owners as the model takes them.
    var modelOwners: [PlacementModel.Owner] {
        zip(owners, ownerNumbers).map { owner, number in
            PlacementModel.Owner(
                place: places[number],
                kind: owner.kind,
                isJoined: owner.isJoined,
                children: owner.children.map { child in
                    PlacementModel.Child(
                        isAccessor: child.isAccessor,
                        line: child.line,
                        column: child.column,
                        isJoined: child.isJoined,
                        isAnalysed: owner.isAnalysed,
                        parameters: child.function.flatMap { Self.kinds[$0] }
                    )
                }
            )
        }
    }

    /// The records and their matches, in the drawn order.
    var joined: SyntaxRecordJoin.Joined {
        var entries: [(record: FunctionRecord, match: SyntaxRecordJoin.Match?)] = []
        for (number, owner) in owners.enumerated() {
            let key = "Lib::Owner\(number)"
            let module = owner.isAnalysed ? 0 : 1
            entries.append((
                Self.record(key, Self.recordKind(owner.kind), SourcePosition(line: 1, column: 1), parent: nil),
                owner.isJoined ? SyntaxRecordJoin.Match(module: module, record: 0) : nil
            ))
            entries += owner.children.enumerated().map { place, child in
                (
                    Self.record(
                        "\(key).child\(place)",
                        child.isAccessor ? .accessor : .function,
                        SourcePosition(line: child.line, column: child.column),
                        parent: key
                    ),
                    child.isJoined
                        ? SyntaxRecordJoin.Match(module: module, record: child.function ?? Self.functions.count)
                        : nil
                )
            }
        }
        let listed = zip(places, entries).sorted { $0.0 < $1.0 }.map(\.1)
        return SyntaxRecordJoin.Joined(records: listed.map(\.record), matches: listed.map(\.match), warnings: [])
    }

    /// The owners and their children, one line each, in ASCII.
    var testDescription: String {
        let lines = zip(owners, modelOwners).flatMap { owner, model in
            ["record \(model.place): \(owner.kind), joined \(owner.isJoined), coupling \(owner.isAnalysed)"]
                + owner.children.map { child in
                    let function = child.function.map { "made\($0)" } ?? "the getter"
                    return "\(child.line):\(child.column) \(child.isAccessor ? "accessor" : "func") "
                        + (child.isJoined ? "joined to \(function)" : "that joined nothing")
                }
        }
        return PBTTrace.ascii(lines.joined(separator: "; ")) + "; places \(places)"
    }

    /// The base's function `place`, which takes `parameters`.
    private static func functionText(_ place: Int, _ parameters: [FunctionBodyDraft.ParameterText]) -> String {
        let texts = parameters.enumerated().map { "one\($0): \($1.text)" }
        return "func made\(place)(\(texts.joined(separator: ", "))) {}\n"
    }

    /// The record kind of an owner.
    private static func recordKind(_ kind: PlacementModel.OwnerKind) -> FunctionKind {
        switch kind {
        case .function:
            .function

        case .initializer:
            .initializer

        case .subscript:
            .subscriptDeclaration
        }
    }

    /// A record of a file no one reads.
    private static func record(
        _ key: String,
        _ kind: FunctionKind,
        _ start: SourcePosition,
        parent: String?
    ) -> FunctionRecord {
        FunctionRecord(
            key: key,
            module: "Lib",
            kind: kind,
            name: "made",
            accessorKind: nil,
            file: "Sources/Lib/File.swift",
            range: SourceSpan(start: start, end: SourcePosition(line: start.line, column: start.column + 1)),
            strippedLines: 1,
            bodyLines: 1,
            parameterCount: nil,
            isDocumented: false,
            isAsync: false,
            bodyHash: "",
            parentKey: parent,
            ifConfig: nil,
            role: .production,
            access: .internal
        )
    }
}
