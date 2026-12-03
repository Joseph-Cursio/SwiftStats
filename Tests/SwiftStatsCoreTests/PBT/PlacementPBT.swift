import PropertyBased
@testable import SwiftStatsCore
import Testing

/// Properties of placement (PRD §6.1, design §4.3) on structurally valid
/// records (`RecordGen.placements`, laid out by `PlacementCase`): records
/// nested and side by side, twins of one range, one start or one end, test
/// and helper records, top-level code on chosen statement lines, and types
/// around roots or over a file, placed at every boundary they have.
/// `PositionPlacement.place(at:end:in:)` puts a position on the innermost
/// record of its roles holding it (no holder strictly inside the result,
/// the least key among equal ranges, top-level code only on its statement
/// lines), else on the innermost type, else on its file (P6.1, checked by
/// postconditions, since the PRD's sentence is the code's algorithm,
/// design D12). Listing the records and types in another order changes no
/// placement of `PositionPlacement`, no attachment of `FindingMapper` and
/// no copy of `CloneMapper`, whose `wholes` are the records each covers,
/// by start, then key (P6.2, design B26). Given an end with a column
/// above 1, a span is unmapped exactly when the position before its end
/// lies past its record's end (P6.3); an end at column 1 is pinned as
/// current behaviour (design B21). `USRJoin.innermost(of:holding:)`, a
/// textual copy of the innermost rule, agrees with placing on every role
/// for records that aren't top-level code (P6.4, a drift guard, not an
/// oracle). Each property has its own examples, calling its shared check,
/// and a meta-test that feeds a planted defect's places to that check.
@Suite("Placement: properties", .tags(.pbt))
struct PlacementPBT {
    /// The base runs of every placement property: twice the engine's 100,
    /// since the user's decision of 2026-11-30 lets the placement
    /// properties take up to 5 s serially, with those that parse files (50
    /// before, under design D4's 1 s cap), so the rate gaps of 50 runs
    /// close. A case places about a hundred positions (a few hundred at
    /// most) on up to 54 records, twice, one to five milliseconds a run in
    /// a debug build:
    /// 200 runs take, serially (`--no-parallel --filter 'PBT$'`, median of
    /// three runs at a load average of 4.5 to 7.1), P6.1 0.49 s, P6.2
    /// 0.91 s, P6.3 0.93 s and P6.4 0.36 s, the slowest run 0.98 s (P6.3),
    /// up from 0.09 to 0.28 s at 50. The rarest class any of them
    /// requires, a line of top-level code's range off its statements,
    /// fires in 229 of `PlacementGenTests`'s 1,000 cases (redrawn when
    /// `RecordGen` began drawing body lines apart from body hashes, after
    /// decision U7), so 200 runs miss it with chance `(1 - 0.229)^200`,
    /// about 3 * 10^-23 (design D14; 50 runs would leave about 2 * 10^-6);
    /// the next rarest, a longer record sharing a start keyed after the
    /// least key of the shorter's range, which P6.2 requires, fires in 259
    /// (about 9 * 10^-27), then types sharing a start that hold a position
    /// no record holds, in 263 (about 3 * 10^-27), then records sharing an
    /// end, in 282 (about 2 * 10^-29), and every other class P6.1, P6.2 or
    /// P6.4 requires in 459 or more. Of P6.3's end classes, counted in
    /// 1,000 cases by `PlacementGenTests`, the rarest, an end past the type
    /// its span goes to, fires in 776 (200 runs miss it with chance about
    /// 10^-130), and the others in 978 or more.
    static let placeRuns = 200
    /// The most breaches a failing check records one by one; the rest are
    /// counted in one more issue.
    static let shownBreaches = 3
    /// The placements a property makes: on every role, then on production
    /// records only.
    static let roles: [PositionPlacement.Roles] = [.every, .production]
    /// A root of file 0 with one body line, the first declaration, no
    /// children.
    static let plainRoot = RecordDraft(
        file: 0,
        declaration: 0,
        isFileScoped: false,
        hash: 0,
        sharesLine: false,
        children: []
    )
    /// A root of file 0 with three body lines and two children, the second
    /// with a child of its own.
    static let nestedRoot = RecordDraft(
        file: 0,
        declaration: 1,
        isFileScoped: false,
        hash: 3,
        sharesLine: false,
        children: [
            RecordDraft(declaration: 0, hash: 0, sharesLine: false, children: []),
            RecordDraft(
                declaration: 1,
                hash: 2,
                sharesLine: false,
                children: [RecordDraft(declaration: 0, hash: 0, sharesLine: false, children: [])]
            )
        ]
    )
    /// A root with twins of its range on both sides of it and of its
    /// start, and types around it with twins named on both sides.
    static let tiedCase = PlacementCase(draft: PlacementDraft(
        drafts: [plainRoot],
        testRoots: 0,
        twins: [
            TwinDraft(record: 0, shape: .equalAfter, isTest: false, keysAgree: false),
            TwinDraft(record: 0, shape: .equalBefore, isTest: false, keysAgree: false),
            TwinDraft(record: 0, shape: .shorter, isTest: false, keysAgree: false)
        ],
        types: [TypeDraft(root: 0, shape: .twinBefore), TypeDraft(root: 0, shape: .twinAfter)],
        topLevelFile: 0,
        statements: 0
    ))
    /// Two plain roots in file 0, top-level code on its free lines 1 and
    /// 5, not 3 (`0b101`), and a nested root in file 1.
    static let topLevelCase = PlacementCase(draft: PlacementDraft(
        drafts: [
            plainRoot,
            plainRoot,
            RecordDraft(
                file: 1,
                declaration: 2,
                isFileScoped: true,
                hash: 3,
                sharesLine: false,
                children: nestedRoot.children
            )
        ],
        testRoots: 0,
        twins: [],
        types: [TypeDraft(root: 2, shape: .wholeFile)],
        topLevelFile: 1,
        statements: 0b101
    ))
    /// A nested root that is test code, with a longer twin of its first
    /// child, a type around it, and a production root with a test twin of
    /// its range.
    static let testCase = PlacementCase(draft: PlacementDraft(
        drafts: [nestedRoot, plainRoot],
        testRoots: 0b1,
        twins: [
            TwinDraft(record: 1, shape: .longer, isTest: false, keysAgree: false),
            TwinDraft(record: 4, shape: .equalBefore, isTest: true, keysAgree: false)
        ],
        types: [TypeDraft(root: 0, shape: .around)],
        topLevelFile: 0,
        statements: 0
    ))

    /// How a check names `roles`.
    static func name(of roles: PositionPlacement.Roles) -> String {
        roles == .every ? "every role" : "production"
    }

    /// The owner text of `type`, as an attachment names a type that isn't
    /// file-scoped (PRD §7.16).
    static func owner(of type: TypeRecord) -> String {
        "\(type.module)::\(type.name)"
    }

    /// Records an issue naming `subject`, in ASCII, for each of the first
    /// `shownBreaches` of `breaches`, and one counting the rest; whether
    /// there are none.
    static func report(_ breaches: [String], subject: String) -> Bool {
        for breach in breaches.prefix(shownBreaches) {
            Issue.record(Comment(rawValue: PBTTrace.ascii("\(subject) fails: it \(breach)")))
        }
        if breaches.count > shownBreaches {
            Issue.record("\(subject) fails in \(breaches.count - shownBreaches) more ways")
        }
        return breaches.isEmpty
    }

    // MARK: P6.1

    /// Invariant: `place` puts each position on a record of its roles
    /// holding it with no such holder strictly inside it and the least key
    /// of its range, top-level code only on its statement lines; else on
    /// the innermost type holding it, the least name of its range; else on
    /// its file.
    /// Why it holds: PRD §6.1 and §7.9's placement sentence ("the latest
    /// start, then the earliest end, then the key; a top-level-code record
    /// only on its statement lines"; §7.8's coverage sentence leaves the
    /// key out), `PositionPlacement`'s header;
    /// the roles: production only by default, every role for the build's
    /// timings (PRD §7.7, M7 design §6.2).
    /// Why it might not: the cases are synthetic (`PlacementCase`): ranges
    /// nest or are disjoint except twins, which share a range, a start or
    /// an end (types share a range or a start); top-level code is
    /// production code and its statement lines lie outside every root; no
    /// type is file-scoped, so a type's owner is `Lib::<name>`; no end is
    /// given (P6.3 covers ends).
    /// Oracle: postconditions (design D12: no reference re-implements the
    /// rule), comparing positions on their own (`PlacementCase.holds`);
    /// planted defects: the key tie-break reversed, the end tie-break
    /// dropped, the statement filter dropped, the roles ignored, each
    /// detected in 20 of 20 runs (step 22), a type's end ignored, in 20 of
    /// 20 (review), and the start tie-break skipped, in 20 of 20
    /// (SwiftMutator, review); the outermost holder, the first listed
    /// holder taken and a type's end ignored (meta-test).
    /// Tier: Strict (stop-ship).
    @Test(
        """
        place puts a position on the innermost holder of its roles, the least key of its range and top-level code \
        only on its statement lines, else on the innermost type, else on its file
        """,
        .timeLimit(PBTBudget.timeLimit)
    )
    func placesOnInnermost() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.placeRuns), input: RecordGen.placements) { input in
            PBTTrace.note(input)
            RecordGen.placementLabels(of: input).forEach(tally.fire)
            let placed = Self.roles.map { roles in
                let placement = PositionPlacement(
                    records: input.records,
                    types: input.types,
                    topLevelLines: input.topLevelLines,
                    fileScopedTypes: [:],
                    roles: roles
                )
                return input.points.map { placement.place(at: $0.position, end: nil, in: $0.file) }
            }
            if Self.checkPlaces(input, placed: placed) == false {
                PBTTrace.firstFailure(input, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.placeAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
