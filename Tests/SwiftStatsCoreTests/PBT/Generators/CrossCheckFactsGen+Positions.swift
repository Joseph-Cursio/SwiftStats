//
//  CrossCheckFactsGen+Positions.swift
//  SwiftStatsCoreTests
//
//  Where `CrossCheckFactsGen`'s references are (M7b, design §6.2.3, §6.6):
//  each `typeEdge` row's and syntax edge's first reference, over a few
//  files, lines and columns, so that places tie on a file and on a line,
//  and sometimes none; a row's twin, a second row of its pair with the same
//  mask at its own place; each syntax edge's target class and reference
//  count; and the shared pair, the two `Collector`s naming one type, one of
//  them only through a typealias, so that two stored edges merge under
//  their key. The files include two that differ in case and one spelled in
//  NFD. The labels are in `CrossCheckFactsGen+PositionLabels`.
//
//  Some of this is synthetic, facts no scan gives, drawn so that the merges
//  come often enough. SwiftStats places every row, so an unplaced row is
//  synthetic; a syntax edge with no placed reference isn't. A scan writes
//  at most one row per USR of the referenced type and USR of the owner, or
//  container, so a twin is synthetic unless one of the two types has two
//  USRs. And SwiftCodeMetrics reads a target class from the target alone,
//  so two edges into one type with two classes are synthetic, the shared
//  pair's among them; in a scan, two classes merge only when a local type
//  shares the target's key with another type.
//

import PropertyBased
@testable import SwiftStatsCore

extension CrossCheckFactsGen {
    /// Where a first reference is.
    struct Place: Hashable, Sendable, CustomStringConvertible {
        /// Its file, line and column; all nil when it has no place.
        let file: String?
        let line: Int?
        let column: Int?

        /// `file:line:column`, as an input's description prints it.
        var description: String {
            guard let file, let line else {
                return "nowhere"
            }
            return "at \(file):\(line)" + (column.map { ":\($0)" } ?? "")
        }

        /// A place, or none.
        init(file: String?, line: Int?, column: Int?) {
            self.file = file
            self.line = line
            self.column = column
        }

        /// `row`'s place.
        init(_ row: CrossCheckFacts.TypeEdge) {
            self.init(file: row.file, line: row.line, column: row.column)
        }

        /// `edge`'s place, which has no column.
        init(_ edge: CrossCheckFacts.SyntaxEdge) {
            self.init(file: edge.file, line: edge.line, column: nil)
        }
    }

    /// Whether a row has a twin, and where.
    enum Twin: Sendable {
        /// No twin.
        case absent
        /// Anywhere.
        case anywhere
        /// On the row's own line, at a column of its own.
        case onLine
    }

    /// A row's place, and its twin's.
    struct RowPlaces: Sendable {
        /// One row, at the first place.
        static let plain = Self(row: places[0], twin: .absent, other: places[0])

        /// The row's place.
        let row: Place
        /// Whether it has a twin.
        let twin: Twin
        /// The twin's place, when it has one.
        let other: Place

        /// The row's place, and its twin's when it has one. A twin on the
        /// row's line is anywhere when either has no place.
        var all: [Place] {
            switch twin {
            case .absent:
                [row]
            case .onLine where row.file != nil && other.file != nil:
                [row, Place(file: row.file, line: row.line, column: other.column)]
            case .anywhere, .onLine:
                [row, other]
            }
        }
    }

    /// What a syntax edge holds beside its kind and alias flag.
    struct EdgeDetail: Sendable {
        /// One reference to a concrete type, at the first place.
        static let plain = Self(targetClass: targetClasses[0], references: 1, place: places[0])

        /// Its target class.
        let targetClass: String
        /// Its credited references.
        let references: Int
        /// Where the first of them is; its column is left out.
        let place: Place
    }

    /// The shared pair's draw: the two `Collector`s naming one type.
    struct SharedPair: Sendable {
        /// Whether the pair is added.
        let added: Bool
        /// The `Collector`s' edges, the first's source `Alpha`'s.
        let edges: [EdgeDraw]
    }

    /// The files references are in, two of them apart only in case and one
    /// spelled in NFD.
    static let referenceFiles = ["Alpha.swift", "alpha.swift", "Beta+Ext.swift", "Ze\u{301}ro.swift"]
    /// The lines and the columns references are at.
    static let referenceSpots = 1...3
    /// How many of `places` are none: a tenth.
    static let unplacedWeight = 4
    /// Every place, then none, `unplacedWeight` times.
    static let places = referenceFiles.flatMap { file in
        referenceSpots.flatMap { line in
            referenceSpots.map { Place(file: file, line: line, column: $0) }
        }
    } + Array(repeating: Place(file: nil, line: nil, column: nil), count: unplacedWeight)
    /// How many times no twin is listed among the twins: three rows in ten
    /// have one.
    static let noTwinWeight = 7
    /// A row's twin, weighted towards none.
    static let twins = Array(repeating: Twin.absent, count: noTwinWeight) + [.anywhere, .anywhere, .onLine]
    /// The target classes of the syntax edges.
    static let targetClasses = ["concrete", "namespace", "protocol", "view"]
    /// How many references a syntax edge has.
    static let referenceCounts = 1...3
    /// How often the shared pair is drawn (assumed: at a tenth, an item
    /// merged from two positions would come in about 50 of 1,000 draws,
    /// under the 68 that 300 runs ask for). Both `Collector`s are then on
    /// the syntax side.
    static let sharedPairRate: Float = 0.3
    /// How often the shared pair's edges are in one file (assumed), so
    /// that their lines alone decide which comes first.
    static let sharedFileRate: Float = 0.5

    /// A row's drawn places.
    static let rowPlaces = zip(Pick.element(of: places), Pick.element(of: twins), Pick.element(of: places))
        .map { row, twin, other in
            RowPlaces(row: row, twin: twin, other: other)
        }

    /// A syntax edge's drawn detail.
    static let edgeDetail = zip(
        Pick.element(of: targetClasses),
        Gen<Int>.value(in: referenceCounts),
        Pick.element(of: places)
    )
    .map { targetClass, references, place in
        EdgeDetail(targetClass: targetClass, references: references, place: place)
    }

    /// A drawn shared pair: two drawn edges, given the `Collector`s as
    /// sources and the first one's target, just one of them, as drawn,
    /// spelled only through a typealias, and sometimes the first one's file.
    static let sharedPair = zip(Gen.bool(sharedPairRate), edgeDraw, edgeDraw, Gen.bool(), Gen.bool(sharedFileRate))
        .map { added, first, second, firstAliased, oneFile in
            let place = second.detail.place
            let file = oneFile && place.file != nil ? first.detail.place.file ?? place.file : place.file
            let detail = EdgeDetail(
                targetClass: second.detail.targetClass,
                references: second.detail.references,
                place: Place(file: file, line: place.line, column: place.column)
            )
            return SharedPair(added: added, edges: added ? [
                EdgeDraw(
                    source: firstCollector,
                    target: first.target,
                    kind: first.kind,
                    aliasOnly: firstAliased,
                    detail: first.detail
                ),
                EdgeDraw(
                    source: secondCollector,
                    target: first.target,
                    kind: second.kind,
                    aliasOnly: firstAliased == false,
                    detail: detail
                )
            ] : [])
        }

    /// The types' draws from `drawn`: the second `Collector` is drawn when
    /// `second` or the shared pair says so, and the pair puts both on the
    /// syntax side.
    static func paired(_ drawn: [TypeDraw], second: Bool, shared: SharedPair) -> [TypeDraw] {
        drawn.enumerated().map { place, draw in
            let paired = shared.added && (place == firstCollector || place == secondCollector)
            let kept = place != secondCollector || second || paired
            return TypeDraw(
                onSyntax: (draw.onSyntax && kept) || paired,
                usrs: kept ? draw.usrs : 0,
                underIf: draw.underIf
            )
        }
    }
}
