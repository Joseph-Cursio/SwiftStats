import Foundation
import PropertyBased
import SwiftCodeMetrics
@testable import SwiftStatsCore
import Testing

/// Properties of `PlatformTableLocator`'s search over a list of
/// directories (M7b design §1.4; M7b PBT round 2): one to three
/// directories written fresh for each run (`LocatorLayoutGen`), whose two
/// table places hold nothing, a good table or something that isn't one.
/// What is read, and what the warning says when nothing is, are compared
/// with a reference written from the design (`TableLocatorModel`).
/// `PlatformTableLocatorTests` holds the other sources, `.file`, `.table`
/// and `.located`. Examples and the planted defects' meta-tests are in
/// `+Examples`.
@Suite("Platform table locator: properties", .tags(.pbt))
struct PlatformTableLocatorPBT {
    /// The base runs. The rarest required class, a good table at both
    /// places of the directory read, comes in 72 of
    /// `LocatorLayoutGenTests`' 1,000 layouts. With the margin of a half
    /// that asks for ln(10^-6) / ln(1 - 0.072 / 1.5), 281 runs.
    static let layoutRuns = 300

    /// What the reference is told `place`, the `index`th tried, holds.
    static func holding(_ place: LocatorLayoutGen.Place, at index: Int) -> TableLocatorModel.Holding {
        switch place {
        case .absent:
            .nothing

        case .empty, .notJSON, .wrongType:
            .otherFile

        case .folder:
            .directory

        case .good:
            .table(LocatorLayoutGen.table(at: index))

        case .missingKey:
            .incomplete
        }
    }

    /// The reference's search over `layout`, written in `directories`.
    static func expected(_ layout: LocatorLayoutGen.Layout, in directories: [URL]) -> TableLocatorModel.Outcome {
        let sides = LocatorLayoutGen.files.count
        return TableLocatorModel.locate(zip(directories, layout.directories).enumerated().map { index, found in
            TableLocatorModel.Directory(
                path: found.0.path,
                nested: holding(found.1[0], at: index * sides),
                flat: holding(found.1[1], at: index * sides + 1)
            )
        })
    }

    /// Whether `located`, the search's result over `layout` written in
    /// `directories`, is the reference's: its table, its file and its
    /// warnings, none of which has a file. Records an issue for each law
    /// that fails.
    static func checkSearch(
        _ located: PlatformTableLocator.Located,
        of layout: LocatorLayoutGen.Layout,
        in directories: [URL]
    ) -> Bool {
        let model = expected(layout, in: directories)
        return FunctionIdentityPBT.holds(
            [
                (
                    located.table == model.table,
                    "reads the table \(located.table.sdkVersion), not \(model.table.sdkVersion)"
                ),
                (
                    located.file?.path == model.file,
                    "names the file \(located.file?.path ?? "nil"), not \(model.file ?? "nil")"
                ),
                (
                    located.warnings.map(\.message) == model.messages,
                    "warns \(located.warnings.map(\.message)), not \(model.messages)"
                ),
                (located.warnings.allSatisfy { $0.file == nil }, "gives a warning a file")
            ],
            subject: "the platform table's search"
        )
    }

    /// Invariant: the table read is the first that decodes, directories in
    /// the order given and in each the Swift Build place before the flat
    /// one, with its file and no warning. When none decodes, the table is
    /// the missing one, with no file and one warning without a file, which
    /// names every directory in order and then the files that were there
    /// and didn't decode, in the order they were tried.
    /// Why it holds: M7b design §1.4 ("In each directory it reads … (the
    /// Swift Build layout), then … (the native build system's flat layout)
    /// … and the first that decodes wins"; "When none does, the table is
    /// …, and the scan warns"), and the header of `PlatformTableLocator`
    /// ("naming any table file that was there but didn't decode").
    /// Why it might not: the design took the clause that names the files,
    /// and the warning having no file, from the program (2026-12-28), so
    /// its words can't judge those two. Assumed bounds: no link, no file
    /// kept from reading by its permissions and no directory given twice.
    /// Oracle: reference (`TableLocatorModel`, written from the design's
    /// words by an author who had not read `PlatformTableLocator`);
    /// shares: `URL.path`, SwiftCodeMetrics' `PlatformTable`, and the
    /// wording of the clause; planted defects: the flat place first and
    /// the bad files not named (meta-tests), the directories reversed, a
    /// bad file that ends its directory's search, and a warning beside a
    /// table that was found.
    /// Tier: Strict (stop-ship).
    @Test(
        "the first table that decodes is read, and when none does one warning names where it looked and what was bad",
        .timeLimit(PBTBudget.timeLimit)
    )
    func firstDecodableTableWins() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.layoutRuns), input: LocatorLayoutGen.drawn) { layout in
            PBTTrace.note(layout)
            LocatorLayoutGen.labels(of: layout).forEach(tally.fire)
            let root = try SnapshotHarness.temporaryDirectory("PlatformTablePBT")
            defer { try? FileManager.default.removeItem(at: root) }
            let directories = try layout.write(under: root)
            let located = PlatformTableLocator.locate(.candidates(directories))
            if Self.checkSearch(located, of: layout, in: directories) == false {
                PBTTrace.firstFailure(layout, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(LocatorLayoutGen.labels, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
