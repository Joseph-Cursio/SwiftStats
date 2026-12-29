//
//  FunctionCouplingMapperPBT+Defects.swift
//  SwiftStatsCoreTests
//
//  Meta-tests that feed planted defects' output to the mapper's checks
//  (test design D15): two receiver columns swapped, and an unknown receiver
//  kind with a count of 0 left out of the warnings.
//

@testable import SwiftStatsCore
import Testing

extension FunctionCouplingMapperPBT {
    /// `receivers` with the counts of `self` and of a type swapped.
    static func swappingSelfAndType(_ receivers: CallReceivers) -> CallReceivers {
        CallReceivers(
            onSelf: receivers.type,
            onSuper: receivers.onSuper,
            type: receivers.onSelf,
            free: receivers.free,
            implicit: receivers.implicit,
            implicitMember: receivers.implicitMember,
            chain: receivers.chain,
            unknown: receivers.unknown
        )
    }

    /// `mapped` with `receivers` and `receiverMessages` in place of its own.
    static func replacing(
        _ mapped: Mapped,
        receivers: CallReceivers,
        receiverMessages: [String]
    ) -> Mapped {
        Mapped(
            .coupling(mapped.coupling ?? empty, unknownReceivers: []),
            messages: mapped.messages,
            receivers: receivers,
            receiverMessages: receiverMessages
        )
    }

    @Test("a planted defect's mapping fails rawValuesMapByTheTable's laws")
    func tableDefectsDetected() throws {
        let drawn = Self.computedCase(Self.numberedReceivers + [
            RawCouplingCase.Receiver(kind: "Self", count: 0),
            RawCouplingCase.Receiver(kind: "Fable", count: 3)
        ])
        let values = try RawCouplingCase.Base().filled(by: drawn)
        let mapped = Self.mapped(drawn, values)
        let check = { (found: Mapped) in
            Self.checkTable(found, status: drawn.status, values: values, receivers: drawn.receiverCounts)
        }

        #expect(check(mapped))
        #expect(mapped.receiverMessages.count == 2)
        PlantedDefect.expectDetected("the self and type columns swapped", sourceLocation: #_sourceLocation) {
            check(Self.replacing(
                mapped,
                receivers: Self.swappingSelfAndType(mapped.receivers),
                receiverMessages: mapped.receiverMessages
            ))
        }
        PlantedDefect.expectDetected(
            "an unknown receiver kind with a count of 0 left out",
            sourceLocation: #_sourceLocation
        ) {
            check(Self.replacing(
                mapped,
                receivers: mapped.receivers,
                receiverMessages: mapped.receiverMessages.filter { $0.contains("Self") == false }
            ))
        }
    }
}
