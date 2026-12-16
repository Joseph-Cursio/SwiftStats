//
//  IndexEdgeListGen.swift
//  SwiftStatsCoreTests
//
//  Random `typeEdge` and `indexSystemModule` lists for
//  `SyntaxCouplingStorePBT.rowsRoundTrip` (M7b, design §5.4, §9.4): rows
//  drawn over small pools of referenced types (one file-scoped, one
//  nested, one in another module), owner referrers from the same pool and
//  container referrers of each description kind, masks over the defined
//  bits only (any subset, empty included), their names read from the
//  reference's table of design §5.2, not from the product's, a first reference or none; a
//  pair drawn twice keeps its first row, as the table's uniqueness asks.
//  System modules are drawn pairs, distinct. Rows are numbered in draw
//  order, not §5.4's: the rows keep the ordinals they are given, and the
//  system modules are read back sorted.
//

import PropertyBased
@testable import SwiftStatsCore

/// Generators of index edge lists.
enum IndexEdgeListGen {
    /// The referenced and owner types.
    static let endpoints = [
        IndexTypeEdge.Endpoint(usr: "s:3Lib5AlphaV", module: "Lib", typePath: "Alpha", typeFile: ""),
        IndexTypeEdge.Endpoint(usr: "s:3Lib4BetaV", module: "Lib", typePath: "Beta", typeFile: ""),
        IndexTypeEdge.Endpoint(usr: "s:3Lib5OuterV5InnerV", module: "Lib", typePath: "Outer.Inner", typeFile: ""),
        IndexTypeEdge.Endpoint(usr: "s:5Other5GammaC", module: "Other", typePath: "Gamma", typeFile: ""),
        IndexTypeEdge.Endpoint(
            usr: "s:3Lib5Fixed33_A",
            module: "Lib",
            typePath: "Fixed",
            typeFile: "Sources/Lib/File.swift"
        )
    ]
    /// The container referrers, one of each description kind.
    static let containers = [
        "record:Lib::func run()", "symbol:s:3Lib3runyyF", "type:Lib|Delta|", "file:Sources/Lib/Main.swift"
    ]
    /// How many rows are drawn.
    static let rowCount = 0...12
    /// How often a mask holds each defined bit.
    static let bitRate: Float = 0.3
    /// How often a row's referrer is an owner.
    static let ownerRate: Float = 0.6
    /// How often a row has a first reference.
    static let placedRate: Float = 0.8
    /// A first reference's lines.
    static let lines = 1...400
    /// Its columns.
    static let columns = 1...120
    /// The system modules' pools.
    static let modules = ["Lib", "Other"]
    /// The system modules.
    static let systemNames = ["Darwin", "Foundation", "Swift", "_Concurrency"]
    /// How many system module pairs are drawn.
    static let systemCount = 0...5

    /// One row, ordinal 0.
    static let row = zip(
        Pick.element(of: endpoints),
        Gen.bool(ownerRate),
        Pick.element(of: endpoints),
        Pick.element(of: containers),
        Gen.bool(bitRate).array(of: CrossCheckReference.Mask.named.count),
        Gen.bool(placedRate),
        Gen<Int>.value(in: lines),
        Gen<Int>.value(in: columns)
    )
    .map { target, isOwner, owner, container, bits, placed, line, column in
        IndexTypeEdge(
            ordinal: 0,
            target: target,
            source: isOwner ? owner : nil,
            fromContainer: isOwner ? nil : container,
            mask: zip(CrossCheckReference.Mask.named, bits).filter(\.1).map(\.0.name),
            file: placed ? "Sources/Lib/Main.swift" : nil,
            line: placed ? line : nil,
            column: placed ? column : nil
        )
    }

    /// One system module pair.
    static let systemModule = zip(Pick.element(of: modules), Pick.element(of: systemNames)).map { module, name in
        IndexSystemModule(module: module, systemModule: name)
    }

    /// The lists: rows unique by pair, renumbered in draw order, and
    /// distinct system modules.
    static let lists = zip(row.array(of: rowCount), systemModule.array(of: systemCount)).map { rows, systems in
        var seen: Set<String> = []
        let unique = rows.filter { row in
            seen.insert("\(row.target.usr)|\(row.source?.usr ?? "")|\(row.fromContainer ?? "")").inserted
        }
        let numbered = unique.enumerated().map { place, row in
            IndexTypeEdge(
                ordinal: place,
                target: row.target,
                source: row.source,
                fromContainer: row.fromContainer,
                mask: row.mask,
                file: row.file,
                line: row.line,
                column: row.column
            )
        }
        var kept: Set<IndexSystemModule> = []
        return IndexEdgeLists(typeEdges: numbered, systemModules: systems.filter { kept.insert($0).inserted })
    }
}
