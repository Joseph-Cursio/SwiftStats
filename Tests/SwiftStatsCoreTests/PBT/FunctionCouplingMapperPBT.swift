import PropertyBased
@testable import SwiftStatsCore
import Testing

/// Properties of the function coupling mapper (M7b, design §2.1, §2.2).
/// Any raw values SwiftCodeMetrics may give (`RawCouplingGen`) are stored,
/// or left out with a warning, by the design's table
/// (`CouplingTableModel`), the receiver kinds no release has among them.
/// Over drafted files each function has the coupling its statements and
/// parameters give by definition (`FunctionBodyModel`), as a scan measures
/// it (`+Bodies`).
/// And over joined records of shapes no scan gives, a subscript takes its
/// parameters from its first accessor that carries any (`PlacementModel`,
/// `+Placement`).
/// Each property has examples that call its check, and meta-tests feed
/// planted defects' output to the checks.
@Suite("Function coupling mapper: properties", .tags(.pbt))
struct FunctionCouplingMapperPBT {
    /// What the mapper gave for one record's raw values.
    struct Mapped {
        /// The coupling to store, nil when none is.
        let coupling: FunctionCoupling?
        /// The warnings, in order.
        let messages: [String]
        /// The columns of the raw receiver counts.
        let receivers: CallReceivers
        /// The warnings for the receiver kinds without a column.
        let receiverMessages: [String]

        /// What `mapping` stores and `messages` says of it, and what the
        /// raw receiver counts gave.
        init(
            _ mapping: FunctionCouplingMapper.Mapping,
            messages: [String],
            receivers: CallReceivers,
            receiverMessages: [String]
        ) {
            coupling = if case .coupling(let stored, _) = mapping {
                stored
            } else {
                nil
            }
            self.messages = messages
            self.receivers = receivers
            self.receiverMessages = receiverMessages
        }
    }

    /// The base runs of `rawValuesMapByTheTable`, over the engine's 100: a
    /// draw costs microseconds. Its rarest required class, two unknown
    /// receiver kinds that form C orders otherwise, comes in 150 of
    /// `RawCouplingGenTests`' 1,000 draws. Design D14's 10⁻⁶ asks for 86
    /// runs, and with the margin of a half ln(10⁻⁶)/ln(1 − 0.150/1.5) =
    /// 131.1, so 132; 300 miss it with chance `(1 - 0.150)^300`, about
    /// 6.7 × 10⁻²².
    static let tableRuns = 300
    /// The key the warnings name.
    static let key = "Lib::func run()"
    /// The classes `rawValuesMapByTheTable` must reach.
    static let tableAntecedents = [
        RawCouplingGen.computed, RawCouplingGen.notApplicable, RawCouplingGen.needsModulePass,
        RawCouplingGen.unknownStatus, RawCouplingGen.unknownKind, RawCouplingGen.unknownZero,
        RawCouplingGen.unknownOrder, RawCouplingGen.kindLeftOut, RawCouplingGen.keptPair,
        RawCouplingGen.valueLeftOut, RawCouplingGen.fanOutDropped
    ]

    /// The fan-out's numbers of the examples' record, as
    /// `RawCouplingGen.totals` takes them: 36 call keys, 6 of them implicit
    /// members and 7 chained.
    static let numberedTotals = [23, 6, 7, 22, 9]
    /// Its parameter counts, the total 16 and each kind its own number.
    static let numberedCounts = [16, 11, 12, 13, 15, 14]

    /// Whether `mapped`, given for `values` with the raw status `status`
    /// and for the receiver counts `receivers`, is what the design's table
    /// says, names and warnings compared scalar by scalar. Records an
    /// issue for each law that fails.
    static func checkTable(
        _ mapped: Mapped,
        status: String,
        values: RawCouplingCase.Values,
        receivers: [String: Int]
    ) -> Bool {
        let wanted = CouplingTableModel.outcome(
            status: status,
            fanOut: values.fanOut,
            parameters: values.parameters,
            common: values.common,
            key: key
        )
        let columns = CouplingTableModel.receivers(receivers)
        return FunctionIdentityPBT.holds(
            [
                (
                    CouplingTableModel.isSame(mapped.coupling, wanted.coupling),
                    "stores \(spelled(mapped.coupling)), not \(spelled(wanted.coupling))"
                ),
                (
                    CouplingTableModel.isSame(mapped.messages, wanted.messages),
                    "warns \(mapped.messages), not \(wanted.messages)"
                ),
                (
                    mapped.receivers == columns.columns,
                    "counts the receivers as \(mapped.receivers), not \(columns.columns)"
                ),
                (
                    CouplingTableModel.isSame(mapped.receiverMessages, columns.messages),
                    "warns of the receiver kinds \(mapped.receiverMessages), not \(columns.messages)"
                )
            ],
            subject: "the mapping of status \(status.debugDescription)"
        )
    }

    /// `coupling`, for a failure's message.
    static func spelled(_ coupling: FunctionCoupling?) -> String {
        coupling.map { "\($0)" } ?? "nothing"
    }

    /// Invariant: a record's raw values are stored by the design's table:
    /// a computed one keeps each number in its own column and its lists
    /// sorted, one whose kind has no coupling keeps all but the fan-out,
    /// any other status stores nothing and gives its warning, and a
    /// receiver kind without a column is counted nowhere and warned of.
    /// Why it holds: design §2.1's table and status mapping, and §1.5 (a
    /// value no case names gives a warning).
    /// Why it might not: SwiftCodeMetrics gives no unknown receiver kind,
    /// its dictionary being keyed by its enum, so the raw counts are asked
    /// of `receivers(_:)` apart; and it collects names in a set, so two
    /// equal in form C are synthetic.
    /// Oracle: reference (`CouplingTableModel`, written from the design by
    /// an author who hadn't read the mapper; it shares SwiftCodeMetrics'
    /// types with the product, and no code); planted defects: `self` and
    /// `T` swapped, an unknown kind with a count of 0 left out (meta-test).
    /// Tier: Strict (stop-ship).
    @Test(
        "any raw status, numbers, names and receiver kinds are stored, or warned of, by the design's table",
        .timeLimit(PBTBudget.timeLimit)
    )
    func rawValuesMapByTheTable() async throws {
        let base = try RawCouplingCase.Base()
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.tableRuns), input: RawCouplingGen.drawn) { drawn in
            PBTTrace.note(drawn)
            RawCouplingGen.labels(of: drawn).forEach(tally.fire)
            let values = base.filled(by: drawn)
            let mapping = FunctionCouplingMapper.map(
                status: drawn.status,
                fanOut: values.fanOut,
                parameters: values.parameters,
                common: values.common
            )
            let counted = FunctionCouplingMapper.receivers(drawn.receiverCounts)
            let mapped = Mapped(
                mapping,
                messages: FunctionCouplingMapper.messages(of: mapping, key: Self.key),
                receivers: counted.receivers,
                receiverMessages: FunctionCouplingMapper.messages(
                    of: .coupling(Self.empty, unknownReceivers: counted.unknown),
                    key: Self.key
                )
            )
            if Self.checkTable(mapped, status: drawn.status, values: values, receivers: drawn.receiverCounts)
                == false {
                PBTTrace.firstFailure(drawn, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.tableAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
