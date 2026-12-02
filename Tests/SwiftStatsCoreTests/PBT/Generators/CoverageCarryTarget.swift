//
//  CoverageCarryTarget.swift
//  SwiftStatsCoreTests
//
//  The records of the shapes package (`CoverageSamples.shapesFiles`) the
//  coverage carry catalogue perturbs: each production record and the test
//  record by name, the subscript, and its two accessors by accessor kind.
//  Each compared perturbation of a record of S's has its own target, so no
//  two compared perturbations of one set touch one record of S's, and
//  their effects don't depend on the order they are applied in; a
//  held-side command removes H's coverage row of a target, which edits H
//  alone.
//

@testable import SwiftStatsCore

/// A record of the shapes package.
enum CoverageCarryTarget: CaseIterable, Sendable {
    /// `Shape.describe()`, a protocol extension member in `Lib`.
    case describe
    /// The subscript's getter.
    case getter
    /// The internal `helper()` in `Lib`.
    case helper
    /// `kit()`, the free function in `Kit`.
    case kit
    /// `Bag.makeIterator()`, a witness.
    case makeIterator
    /// The subscript's setter.
    case setter
    /// `Bag`'s subscript itself.
    case subscriptDeclaration
    /// The test target's `testBag()`.
    case testBag
    /// `Bag.total()`.
    case total

    /// Whether `record` is this target.
    func matches(_ record: FunctionRecord) -> Bool {
        switch self {
        case .getter:
            return record.accessorKind == "get"

        case .setter:
            return record.accessorKind == "set"

        case .subscriptDeclaration:
            return record.kind == .subscriptDeclaration && record.accessorKind == nil

        case .describe, .helper, .kit, .makeIterator, .testBag, .total:
            return record.accessorKind == nil && record.name == "\(self)"
        }
    }
}
