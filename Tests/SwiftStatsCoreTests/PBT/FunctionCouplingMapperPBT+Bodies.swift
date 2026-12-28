//
//  FunctionCouplingMapperPBT+Bodies.swift
//  SwiftStatsCoreTests
//
//  Function coupling over drafted files (M7b, design §2.1, §2.2, §3.1), as
//  a scan measures it: each function's record has the coupling its drafted
//  statements and parameters give by `FunctionBodyModel`, whether it joined
//  a SwiftCodeMetrics record of its own or, a subscript with explicit
//  accessors, takes its parameters through them; and the join warns of
//  nothing but a function in a macro's arguments.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

extension FunctionCouplingMapperPBT {
    /// What a scan gave for a drafted file.
    struct MeasuredFile {
        /// The records of its drafted functions, in the scan's order.
        let records: [FunctionRecord]
        /// Every warning.
        let warnings: [ScanWarning]

        /// The records of `measured` that start where `draft` puts its
        /// drafted functions: on the first line, when one stands there, or
        /// from the first drawn member on.
        init(_ measured: ScanMeasurements, draft: FunctionBodyDraft) {
            let firstLine = draft.rendered.firstMemberLine
            records = measured.records.filter { record in
                let line = record.range.start.line
                return line >= firstLine || line == 1 && draft.opening != .scaffold
            }
            warnings = measured.warnings
        }

        /// `records` and `warnings`, as a planted defect would give them.
        init(records: [FunctionRecord], warnings: [ScanWarning]) {
            self.records = records
            self.warnings = warnings
        }
    }

    /// The base runs of `couplingFollowsTheDraft`, over the engine's 100:
    /// each run measures a file. Its rarest required class, a function with
    /// a keyed call in a closure, comes in 180 of `FunctionBodyGenTests`'
    /// 1,000 draws. Design D14's 10⁻⁶ asks for 70 runs, and with the margin
    /// of a half ln(10⁻⁶)/ln(1 − 0.18/1.5) = 108.1, so 109; 200 miss it
    /// with chance `(1 - 0.18)^200`, about 5.8 × 10⁻¹⁸.
    static let bodyRuns = 200
    /// The path of the one file.
    static let bodyPath = "Sources/Lib/File.swift"
    /// The classes `couplingFollowsTheDraft` must reach.
    static let bodyAntecedents = [
        FunctionBodyGen.accessorSubscript, FunctionBodyGen.placedKind, FunctionBodyGen.oneLineAccessors,
        FunctionBodyGen.propertyAccessor, FunctionBodyGen.markedFunction, FunctionBodyGen.unmarkedFunction,
        FunctionBodyGen.nestedFunction, FunctionBodyGen.shorthandSubscript, FunctionBodyGen.closureFunction,
        FunctionBodyGen.initialValue, FunctionBodyGen.macroArgument, FunctionBodyGen.repeatedKey,
        FunctionBodyGen.sharedBaseName, FunctionBodyGen.keylessCall
    ]

    /// Whether `measured` holds a record for each function `rendered`
    /// drafts, in source order, each with the model's coupling, and warns
    /// of a function in a macro's arguments and of nothing else. Records an
    /// issue for each law that fails.
    static func checkBodies(_ measured: MeasuredFile, _ rendered: FunctionBodyDraft.Rendered) -> Bool {
        let named = { (kind: FunctionKind, name: String, accessor: String?) in
            "\(kind.rawValue) \(name)" + (accessor.map { " \($0)" } ?? "")
        }
        let found = measured.records.map { named($0.kind, $0.name, $0.accessorKind) }
        let wanted = rendered.drafted.map { named($0.kind, $0.name, $0.accessorKind) }
        let differing = zip(measured.records, rendered.drafted).filter { record, drafted in
            CouplingTableModel.isSame(record.coupling, drafted.coupling) == false
        }
        let warnings = rendered.macroLine.map { line in
            ["complexity of hidden() at line \(line) (inside a macro's arguments?) joins no record"]
        } ?? []
        return FunctionIdentityPBT.holds(
            [
                (found == wanted, "has the records \(found), not \(wanted)"),
                (
                    found != wanted || differing.isEmpty,
                    "gives " + differing.map { record, drafted in
                        "\(record.key) \(spelled(record.coupling)), not \(spelled(drafted.coupling))"
                    }
                    .joined(separator: "; ")
                ),
                (
                    measured.warnings.map(\.message) == warnings,
                    "warns \(measured.warnings.map(\.message)), not \(warnings)"
                ),
                (measured.warnings.allSatisfy { $0.file == bodyPath }, "warns of another file")
            ],
            subject: "the drafted file's coupling"
        )
    }

    /// Invariant: each function of a drafted file has a record with the
    /// coupling its statements and parameters give by definition: its own
    /// for a `func`, an `init`, an accessor or a shorthand subscript, and
    /// its parameter kinds alone, through its accessors, for a subscript
    /// with explicit ones; a function in a macro's arguments has none and
    /// is warned of, and nothing else is.
    /// Why it holds: design §2.1 (what each column counts), §2.2 (a
    /// subscript's parameters are its first accessor's, which keeps none)
    /// and §3.1 (the two tools' records join by position and kind, a byte
    /// order mark counted in line 1's columns).
    /// Why it might not: SwiftCodeMetrics reads names by its own rules, so
    /// the pieces are ones its Spec settles; a type in brackets in an
    /// expression isn't drawn.
    /// Oracle: model (`FunctionBodyModel`, over the drafted pieces, written
    /// from SwiftCodeMetrics' Spec 7.5 and 8.1 to 8.3 and the design; it
    /// parses nothing and shares only the result's type with the product);
    /// planted defects: a chained key counted in the headline, an accessor
    /// that keeps its parameters (meta-test).
    /// Tier: Strict (stop-ship).
    @Test(
        "each function of a drafted file has the coupling its statements and parameters give by definition",
        .timeLimit(PBTBudget.timeLimit)
    )
    func couplingFollowsTheDraft() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.bodyRuns), input: FunctionBodyGen.drafted) { draft in
            PBTTrace.note(draft)
            FunctionBodyGen.labels(of: draft).forEach(tally.fire)
            guard let made = try? CouplingPackage(single: draft.bytes, path: "File.swift") else {
                Issue.record("the drafted file couldn't be written")
                return
            }
            defer { made.remove() }
            let measured = PackageScanner.measure(
                made.targets,
                root: made.root,
                configuration: SwiftStatsConfiguration(),
                moduleNames: made.names,
                platformTable: SyntaxWalkHarness.fixtureTable
            )
            if Self.checkBodies(MeasuredFile(measured, draft: draft), draft.rendered) == false {
                PBTTrace.firstFailure(draft, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.bodyAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
