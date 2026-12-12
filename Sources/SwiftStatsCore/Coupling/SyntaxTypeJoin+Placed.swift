//
//  SyntaxTypeJoin+Placed.swift
//  SwiftStatsCore
//
//  SwiftStats' type records placed in the trees (M7b, design §3.9): each
//  record's tree bytes, from its start to one past its last byte, and the
//  records of each file, so the joins and the reference attribution can
//  ask which records hold an offset.
//

extension SyntaxTypeJoin {
    /// The type records with their tree bytes.
    struct PlacedRecords: Sendable {
        /// The type records, as the scan collected them.
        let types: [TypeRecord]
        /// Each record's tree bytes, at its place; nil for a file not parsed.
        let ranges: [Range<Int>?]
        /// The places of each file's records, by path.
        let byFile: [String: [Int]]
        /// The trees' offsets.
        let offsets: TreeOffsets

        /// `types` placed by `offsets`.
        init(_ types: [TypeRecord], offsets: TreeOffsets) {
            self.types = types
            self.offsets = offsets
            ranges = types.map { offsets.range(of: $0.range, in: $0.file) }
            var places: [String: [Int]] = [:]
            for (index, record) in types.enumerated() {
                places[record.file, default: []].append(index)
            }
            byFile = places
        }

        /// The places of `file`'s records whose tree bytes hold `offset`.
        func holding(_ offset: Int, in file: String) -> [Int] {
            (byFile[file] ?? []).filter { ranges[$0]?.contains(offset) == true }
        }

        /// The places of `file`'s extension records.
        func extensions(in file: String) -> [Int] {
            (byFile[file] ?? []).filter { types[$0].kind == .extensionDeclaration }
        }

        /// Whether the record at `outer` holds the record at `inner`'s
        /// whole tree bytes.
        func contains(_ outer: Int, _ inner: Int) -> Bool {
            guard let outerRange = ranges[outer], let innerRange = ranges[inner] else {
                return false
            }
            return outerRange.lowerBound <= innerRange.lowerBound && innerRange.upperBound <= outerRange.upperBound
        }

        /// Whether the record at `lhs` comes before the one at `rhs` as a
        /// primary record does (design §3.2): by file in the walk's order,
        /// `NFC.precedes` with code point order breaking a tie (§1.3), so
        /// the primary record is the declaration SwiftCodeMetrics reads
        /// first; then start line and column.
        func primaryPrecedes(_ lhs: Int, _ rhs: Int) -> Bool {
            let left = types[lhs]
            let right = types[rhs]
            if left.file.unicodeScalars.elementsEqual(right.file.unicodeScalars) == false {
                if NFC.precedes(left.file, right.file) {
                    return true
                }
                return NFC.precedes(right.file, left.file) == false && CodePointOrder.precedes(left.file, right.file)
            }
            return (left.range.start.line, left.range.start.column) < (right.range.start.line, right.range.start.column)
        }
    }
}
