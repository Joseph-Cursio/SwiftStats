//
//  TypeEdgeEvidence.swift
//  SwiftStatsCore
//
//  What the counted references of one referrer to one production type
//  give a `typeEdge` row (M7b, design §5.1): the OR of their mask bits
//  (`TypeEdgeMask`), the first of their positions, by file in code point
//  order, then line, then column, and the spelling of a referrer that is a
//  container: two containers whose descriptions are canonically equal are
//  one referrer, spelled as the first of them in code point order (erratum
//  E14's rule), so the row doesn't depend on which file is read first.
//

/// The OR-ed mask, first position and container spelling of one referrer
/// pair's references.
struct TypeEdgeEvidence {
    /// A referrer of a production type, as M7's fan-in counts it.
    struct Pair: Hashable {
        /// The referrer: an owning type, or a container with none.
        let referrer: ReferenceGraph.TypeReferrer
        /// The referenced type's USR.
        let referenced: SpelledName
    }

    /// The bits, OR-ed.
    private(set) var mask: TypeEdgeMask
    /// The first reference's file.
    private(set) var file: String
    /// Its line.
    private(set) var line: Int
    /// Its column.
    private(set) var column: Int
    /// The referring container's description; nil when the referrer is an
    /// owning type.
    private(set) var container: String?

    /// Adds the evidence of another reference of the same pair.
    mutating func add(_ other: Self) {
        mask.formUnion(other.mask)
        let earlier = if other.file.unicodeScalars.elementsEqual(file.unicodeScalars) {
            (other.line, other.column) < (line, column)
        } else {
            CodePointOrder.precedes(other.file, file)
        }
        if earlier {
            file = other.file
            line = other.line
            column = other.column
        }
        if let spelling = other.container, container.map({ CodePointOrder.precedes(spelling, $0) }) ?? true {
            container = spelling
        }
    }
}
