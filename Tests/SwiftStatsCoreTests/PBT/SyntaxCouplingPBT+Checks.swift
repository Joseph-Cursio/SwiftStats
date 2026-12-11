//
//  SyntaxCouplingPBT+Checks.swift
//  SwiftStatsCoreTests
//
//  The shared checks of the syntax coupling properties (M7b, design §2.4,
//  §9.4), each stating its law once and recording an issue per law that
//  fails: `ce` against the stored edges, the stored cycles against a
//  reachability model and §2.4's numbering, and two orders' blocks
//  byte for byte.
//

import Foundation
@testable import SwiftStatsCore
import Testing

extension SyntaxCouplingPBT {
    /// What `walkIsOrderFree` compares, encoded with sorted keys: the
    /// scan JSON's `syntaxCoupling`, each target's module values and the
    /// coupling's warnings.
    struct OrderView: Encodable {
        /// The block.
        let syntaxCoupling: SyntaxCouplingReport
        /// The module values, by target.
        let moduleValues: [String: SyntaxModuleValues]
        /// The warnings.
        let warnings: [ScanWarning]
    }

    /// A 2-cycle's size.
    static let pairSize = 2
    /// How many bytes before the first difference a failure shows.
    static let contextBefore = 60
    /// How many bytes from there it shows.
    static let contextLength = 120

    /// The cycle classes `report`'s stored cycles fall in.
    static func storedCycleLabels(_ report: SyntaxCouplingReport) -> [String] {
        let sizes = report.typeCycles.map(\.members.count)
        return [
            (sizes.contains(pairSize), storedTwoCycle),
            (sizes.contains { $0 > pairSize }, storedLongCycle),
            (Set(sizes).count < sizes.count, storedSameSize)
        ].filter(\.0).map(\.1)
    }

    /// `identity`'s parts joined, for a law's message.
    static func name(_ identity: SyntaxTypeIdentity) -> String {
        identity.parts.joined(separator: "|")
    }

    /// Whether `lhs` comes before `rhs` in identity order: their parts
    /// compared one by one, each by its Unicode scalars' values, written
    /// here apart from `CodePointOrder`.
    static func identityPrecedes(_ lhs: SyntaxTypeIdentity, _ rhs: SyntaxTypeIdentity) -> Bool {
        lhs.parts.lexicographicallyPrecedes(rhs.parts) { first, second in
            first.unicodeScalars.lexicographicallyPrecedes(second.unicodeScalars)
        }
    }

    /// `built`'s block, module values and warnings as JSON, keys sorted.
    static func json(_ built: SyntaxCouplingBuilder.Built) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let view = OrderView(
            syntaxCoupling: built.report,
            moduleValues: built.moduleValues,
            warnings: built.warnings
        )
        return (try? encoder.encode(view)) ?? Data()
    }

    /// Whether every stored type of `built`'s block has a `ceTotal` equal
    /// to its four classes' sum and to its stored out-edges, and a
    /// `caWithinModule` equal to its stored in-edges' distinct sources, no
    /// edge dropped (design §2.3, §2.4). Records an issue for each law that
    /// fails.
    static func checkEdgeCounts(_ built: SyntaxCouplingBuilder.Built) -> Bool {
        let report = built.report
        var outEdges: [SyntaxTypeIdentity: Int] = [:]
        var sources: [SyntaxTypeIdentity: Set<SyntaxTypeIdentity>] = [:]
        for edge in report.typeEdges {
            outEdges[edge.source, default: 0] += 1
            sources[edge.target, default: []].insert(edge.source)
        }
        var laws: [(holds: Bool, law: String)] = []
        for type in report.types {
            let classes = type.ceConcrete + type.ceProtocol + type.ceView + type.ceNamespace
            let out = outEdges[type.identity] ?? 0
            let referrers = sources[type.identity]?.count ?? 0
            let named = name(type.identity)
            laws.append((type.ceTotal == classes, "gives \(named) ceTotal \(type.ceTotal), its classes \(classes)"))
            laws.append((type.ceTotal == out, "gives \(named) ceTotal \(type.ceTotal) over \(out) stored out-edges"))
            laws.append((
                type.caWithinModule == referrers,
                "gives \(named) caWithinModule \(type.caWithinModule) over \(referrers) stored in-edge sources"
            ))
        }
        let dropped = built.warnings.filter { $0.message.contains("type edges in") }.map(\.message)
        laws.append((dropped.isEmpty, "drops type edges: \(dropped.joined(separator: "; "))"))
        return FunctionIdentityPBT.holds(laws, subject: "building the syntax coupling")
    }

    /// The cycles `report`'s stored edges give by `ReachabilityModel`, each
    /// a component of two or more stored types, numbered as design §2.4
    /// says: largest first, then by first member, members in identity
    /// order.
    static func expectedCycles(_ report: SyntaxCouplingReport) -> [SyntaxCouplingReport.TypeCycle] {
        let components = ReachabilityModel.components(
            nodes: report.types.map(\.identity),
            edges: report.typeEdges.map { ($0.source, $0.target) }
        )
        let ordered = components.map { $0.sorted(by: identityPrecedes) }.sorted { lhs, rhs in
            guard lhs.count == rhs.count else {
                return lhs.count > rhs.count
            }
            return identityPrecedes(lhs[0], rhs[0])
        }
        return ordered.enumerated().map { place, members in
            SyntaxCouplingReport.TypeCycle(number: place + 1, members: members)
        }
    }

    /// Whether `report`'s stored cycles are the strongly connected
    /// components of two or more of its stored edges, numbered and ordered
    /// as design §2.4 says, and each type's cycle number is its cycle's.
    /// Records an issue for each law that fails.
    static func checkCycles(_ report: SyntaxCouplingReport) -> Bool {
        let expected = expectedCycles(report)
        let text = { (cycles: [SyntaxCouplingReport.TypeCycle]) in
            cycles.map { "\($0.number): " + $0.members.map(name).joined(separator: ", ") }.joined(separator: "; ")
        }
        var numbers: [SyntaxTypeIdentity: Int] = [:]
        for cycle in expected {
            for member in cycle.members {
                numbers[member] = cycle.number
            }
        }
        let misnumbered = report.types.filter { $0.cycle != numbers[$0.identity] }.map { type in
            "\(name(type.identity)) \(type.cycle.map(String.init) ?? "none")"
        }
        return FunctionIdentityPBT.holds(
            [
                (report.typeCycles == expected, "stores cycles [\(text(report.typeCycles))], not [\(text(expected))]"),
                (misnumbered.isEmpty, "numbers types [\(misnumbered.joined(separator: "; "))] apart from their cycles")
            ],
            subject: "building the syntax coupling"
        )
    }

    /// Whether `permuted`, the JSON of a scan given the targets and files
    /// in another order, is byte for byte `original`. Records an issue
    /// naming the first byte that differs when not.
    static func checkOrderFree(original: Data, permuted: Data) -> Bool {
        let first = Array(zip(original, permuted)).firstIndex { $0 != $1 } ?? min(original.count, permuted.count)
        let context = { (data: Data) in
            String(bytes: data.dropFirst(max(0, first - contextBefore)).prefix(contextLength), encoding: .utf8)
                ?? "(not UTF-8)"
        }
        return FunctionIdentityPBT.holds(
            [
                (
                    original == permuted,
                    "differs from byte \(first): [\(context(original))] against [\(context(permuted))]"
                )
            ],
            subject: "the syntax coupling of another walk order"
        )
    }
}
