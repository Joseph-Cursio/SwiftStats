//
//  TypeEdgeEvidence.swift
//  SwiftStatsCore
//
//  What the counted references of one referrer to one production type
//  give a `typeEdge` row (M7b, design §5.1): the OR of their mask bits
//  (`TypeEdgeMask`) and the first of their positions, by file in code
//  point order, then line, then column.
//

/// The OR-ed mask and first position of one referrer pair's references.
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

    /// Adds a reference at `line` and `column` in `file` with `bits`.
    mutating func add(_ bits: TypeEdgeMask, file other: String, line otherLine: Int, column otherColumn: Int) {
        mask.formUnion(bits)
        let earlier = if other.unicodeScalars.elementsEqual(file.unicodeScalars) {
            (otherLine, otherColumn) < (line, column)
        } else {
            CodePointOrder.precedes(other, file)
        }
        if earlier {
            file = other
            line = otherLine
            column = otherColumn
        }
    }
}
