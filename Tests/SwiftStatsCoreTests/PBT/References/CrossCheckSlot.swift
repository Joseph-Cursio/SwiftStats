//
//  CrossCheckSlot.swift
//  SwiftStatsCoreTests
//
//  What names one cross-check item (M7b PBT round 2): its family,
//  its side and its key, spelled with `CrossCheckWorld`'s labels. An item's
//  other fields are the fields model's to judge.
//
//  | Family | Key |
//  |---|---|
//  | `modulePairs` | importing target, imported module |
//  | `moduleValues` | target, value |
//  | `edges` | referring type, referenced type |
//  | `referrers` | referenced type, referring type or container |
//  | `cycles` | its members, sorted |
//  | `testModules` | target |
//

@testable import SwiftStatsCore

/// The place of one item: its family, side and key.
struct CrossCheckSlot: Hashable, Sendable, CustomStringConvertible {
    /// Its family.
    let family: CrossCheckFamily
    /// The side that holds it; nil for a module value.
    let side: CrossCheckSide?
    /// Its key, as the header's table gives it.
    let key: [String]

    /// Its family, side and key on one line.
    var description: String {
        "\(family.rawValue) \(side?.rawValue ?? "both") " + key.joined(separator: " > ")
    }

    /// Creates the slot. Fields are documented on their properties.
    init(_ family: CrossCheckFamily, _ side: CrossCheckSide?, _ key: [String]) {
        self.family = family
        self.side = side
        self.key = key
    }

    /// The slot `item` fills, read from its printed fields.
    init(of item: CrossCheckItem) {
        self.init(item.family, item.side, Self.key(of: item.detail))
    }

    /// The key of `detail`.
    private static func key(of detail: CrossCheckItem.Detail) -> [String] {
        switch detail {
        case .indexPair(let pair):
            [pair.fromModule, pair.toModule]

        case .syntaxPair(let pair):
            [pair.fromModule, pair.toModule]

        case .moduleValue(let value):
            [value.module, value.value]

        case .indexEdge(let edge):
            [label(edge.source), label(edge.target)]

        case .syntaxEdge(let edge):
            [label(edge.source), label(edge.target)]

        case .indexReferrer(let referrer):
            [label(referrer.target), referrer.source.map(label) ?? referrer.fromContainer ?? ""]

        case .syntaxReferrer(let referrer):
            [label(referrer.target), label(referrer.source)]

        case let .cycle(cycle, _):
            cycle.members.map(label).sorted()

        case .testModule(let module):
            [module.module]
        }
    }

    /// The label of `endpoint`, with the function it prints.
    private static func label(_ endpoint: CrossCheckEndpoint) -> String {
        let plain = CrossCheckWorld.label(
            SyntaxTypeIdentity(
                module: endpoint.module,
                typePath: endpoint.typePath,
                typeFile: endpoint.typeFile,
                kindClass: endpoint.kindClass,
                localTo: ""
            )
        )
        return endpoint.localTo.map { CrossCheckWorld.label(plain, in: $0) } ?? plain
    }
}
