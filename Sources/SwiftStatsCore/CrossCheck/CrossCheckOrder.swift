//
//  CrossCheckOrder.swift
//  SwiftStatsCore
//
//  How cross-check items are ordered (M7b, design §6.7): by family, kind in
//  list order and side (`index`, `syntax`, none), then by the item's key, a
//  list of texts compared element by element with `NFC.precedes` and code
//  point order breaking ties (with the module value's place in the value
//  order, and a cycle's size, as numbers), then by its first reference's
//  position, file in code point order. The items only list, so the key
//  compares in NFC; keys are unique within a family and side, so the
//  position never decides.
//

/// One part of a cross-check item's sort key.
enum CrossCheckOrder: Hashable, Sendable {
    /// A text listed in NFC by its bytes, code points breaking a tie.
    case listed(String)
    /// A number.
    case number(Int)
    /// A text in code point order.
    case scalars(String)

    /// The parts of a position: file in code point order, then line and
    /// column; none without a file.
    static func position(file: String?, line: Int?, column: Int?) -> [Self] {
        guard let file else {
            return []
        }
        return [.scalars(file), .number(line ?? 0), .number(column ?? 0)]
    }

    /// The parts of `texts`, each listed in NFC.
    static func listed(_ texts: [String]) -> [Self] {
        texts.map(Self.listed)
    }

    /// Whether the key `lhs` comes before `rhs`, part by part, a key
    /// beginning the other first.
    static func precedes(_ lhs: [Self], _ rhs: [Self]) -> Bool {
        for (left, right) in zip(lhs, rhs) {
            let compared = compare(left, right)
            if compared != 0 {
                return compared < 0
            }
        }
        return lhs.count < rhs.count
    }

    /// Below 0 when `lhs` comes first, above when `rhs` does, 0 when
    /// neither; a number comes before a text, and a text listed in NFC
    /// before one in code point order.
    private static func compare(_ lhs: Self, _ rhs: Self) -> Int {
        switch (lhs, rhs) {
        case let (.number(left), .number(right)):
            return left == right ? 0 : (left < right ? -1 : 1)
        case let (.listed(left), .listed(right)):
            return order(left, right, by: FunctionCouplingMapper.textPrecedes)
        case let (.scalars(left), .scalars(right)):
            return order(left, right, by: CodePointOrder.precedes)
        case (.number, _):
            return -1
        case (_, .number):
            return 1
        case (.listed, _):
            return -1
        case (.scalars, _):
            return 1
        }
    }

    /// Below 0 when `before` puts `lhs` first, above when it puts `rhs`
    /// first, 0 when neither.
    private static func order(_ lhs: String, _ rhs: String, by before: (String, String) -> Bool) -> Int {
        if before(lhs, rhs) {
            return -1
        }
        return before(rhs, lhs) ? 1 : 0
    }
}
