//
//  PlacementOrder.swift
//  SwiftStatsCoreTests
//
//  P6.2's input (design §4.3): a placement case and a drawn order to list
//  its records and types in. Record `i` and type `i` take order key `i`
//  modulo the key count, and each list is sorted by key, ties by index, so
//  all-zero keys keep the case's own order and the keys shrink toward it.
//

@testable import SwiftStatsCore
import Testing

/// A placement case listed in a drawn order.
struct PlacementOrder: Sendable, CustomTestStringConvertible {
    /// The case.
    let input: PlacementCase
    /// The order keys.
    let keys: [Int]

    /// The case, then the keys.
    var testDescription: String {
        "\(input.testDescription); order keys \(keys)"
    }

    /// The case's records in the drawn order.
    var records: [FunctionRecord] {
        reordered(input.records)
    }

    /// The case's types in the drawn order.
    var types: [TypeRecord] {
        reordered(input.types)
    }

    /// `elements` sorted by their indices' order keys, ties by index.
    func reordered<Element>(_ elements: [Element]) -> [Element] {
        guard keys.isEmpty == false else {
            return elements
        }
        return elements.indices
            .sorted { (keys[$0 % keys.count], $0) < (keys[$1 % keys.count], $1) }
            .map { elements[$0] }
    }
}
