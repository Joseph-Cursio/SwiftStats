//
//  FunctionCouplingMapperPBT+Examples.swift
//  SwiftStatsCoreTests
//
//  Named examples of the mapper's table (M7b, design §2.1), each calling
//  the property's check: every receiver kind with a count of its own, a
//  status no release has, and unknown receiver kinds that code points and
//  form C order differently.
//

@testable import SwiftStatsCore
import Testing

extension FunctionCouplingMapperPBT {
    /// A coupling with nothing in it, for asking what is said of receiver
    /// kinds alone.
    static let empty = FunctionCoupling(status: .computed, fanOut: nil, parameters: nil, common: nil)

    /// The eight kinds SwiftCodeMetrics has, counted 1 to 8.
    static let numberedReceivers = RawCouplingGen.kinds.enumerated().map { place, kind in
        RawCouplingCase.Receiver(kind: kind, count: place + 1)
    }

    /// A computed record with every value, its receivers `receivers`.
    static func computedCase(_ receivers: [RawCouplingCase.Receiver]) -> RawCouplingCase {
        RawCouplingCase(
            group: .computed,
            status: "computed",
            totals: RawCouplingGen.totals(numberedTotals),
            parameters: RawCouplingCase.Counts(numbers: numberedCounts),
            lists: RawCouplingCase.Lists(names: [["two", "one"], ["two"], ["Box.b", "Box.a"], ["Box.b"], ["Box.a"]]),
            receivers: receivers
        )
    }

    /// What the mapper gives for `drawn`'s `values`.
    static func mapped(_ drawn: RawCouplingCase, _ values: RawCouplingCase.Values) -> Mapped {
        let mapping = FunctionCouplingMapper.map(
            status: drawn.status,
            fanOut: values.fanOut,
            parameters: values.parameters,
            common: values.common
        )
        let counted = FunctionCouplingMapper.receivers(drawn.receiverCounts)
        return Mapped(
            mapping,
            messages: FunctionCouplingMapper.messages(of: mapping, key: key),
            receivers: counted.receivers,
            receiverMessages: FunctionCouplingMapper.messages(
                of: .coupling(empty, unknownReceivers: counted.unknown),
                key: key
            )
        )
    }

    @Test("receiver kinds counted 1 to 8 each keep their own column")
    func everyReceiverDistinct() throws {
        let drawn = Self.computedCase(Self.numberedReceivers)
        let values = try RawCouplingCase.Base().filled(by: drawn)
        let mapped = Self.mapped(drawn, values)
        let receivers = mapped.coupling?.fanOut?.byReceiver

        #expect(Self.checkTable(mapped, status: drawn.status, values: values, receivers: drawn.receiverCounts))
        #expect(receivers == CallReceivers(
            onSelf: 1,
            onSuper: 2,
            type: 3,
            free: 4,
            implicit: 5,
            implicitMember: 6,
            chain: 7,
            unknown: 8
        ))
        #expect(mapped.coupling?.common?.globals == ["one", "two"])
        #expect(mapped.messages.isEmpty)
    }

    @Test("a status no release has stores nothing and is named in a warning")
    func unknownStatusWarns() throws {
        let given = Self.computedCase(Self.numberedReceivers)
        let drawn = RawCouplingCase(
            group: .unknown,
            status: "Computed",
            totals: given.totals,
            parameters: given.parameters,
            lists: given.lists,
            receivers: given.receivers
        )
        let values = try RawCouplingCase.Base().filled(by: drawn)
        let mapped = Self.mapped(drawn, values)

        #expect(Self.checkTable(mapped, status: drawn.status, values: values, receivers: drawn.receiverCounts))
        #expect(mapped.coupling == nil)
        #expect(mapped.messages == ["unknown SwiftCodeMetrics coupling status \"Computed\""])
    }

    @Test("unknown receiver kinds are warned of in code point order, where form C would turn them round")
    func unknownReceiversSortByCodePoint() throws {
        let drawn = Self.computedCase([
            RawCouplingCase.Receiver(kind: "Fable", count: 1),
            RawCouplingCase.Receiver(kind: "E\u{301}cho", count: 0),
            RawCouplingCase.Receiver(kind: "self", count: 2)
        ])
        let values = try RawCouplingCase.Base().filled(by: drawn)
        let mapped = Self.mapped(drawn, values)

        #expect(NFC.precedes("Fable", "E\u{301}cho"))
        #expect(Self.checkTable(mapped, status: drawn.status, values: values, receivers: drawn.receiverCounts))
        #expect(mapped.receiverMessages == ["E\u{301}cho", "Fable"].map { kind in
            "unknown SwiftCodeMetrics receiver kind \"\(kind)\""
        })
        #expect(mapped.receivers.total == 2)
    }
}
