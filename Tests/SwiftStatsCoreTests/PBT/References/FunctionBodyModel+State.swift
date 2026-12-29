//
//  FunctionBodyModel+State.swift
//  SwiftStatsCoreTests
//
//  The shared state a drafted function's mentions reach, by the
//  definitions of SwiftCodeMetrics' Spec 8.2. Its author had read what
//  `FunctionBodyModel.swift` lists, and no source or test of the product.
//
//  Readings: a computed static is a static and no mutable one; a singleton
//  of a module's type is stored, and is in the statics too, and in the
//  mutable statics when it is a `var`; an outside type's is in the
//  singletons alone, and its other members are in no list.
//

@testable import SwiftStatsCore

extension FunctionBodyModel {
    /// The names of one function's shared state, in no order.
    private struct Names {
        /// The globals.
        var globals: Set<String> = []
        /// The globals that are a stored `var`.
        var mutableGlobals: Set<String> = []
        /// The statics of the module's types.
        var statics: Set<String> = []
        /// The statics that are a stored `var`.
        var mutableStatics: Set<String> = []
        /// The singletons.
        var singletons: Set<String> = []
    }

    /// The five lists of `references`, each name once.
    static func common(of references: Set<Reference>) -> FunctionCoupling.Common {
        var names = Names()
        for reference in references {
            add(reference, to: &names)
        }
        return FunctionCoupling.Common(
            globals: CouplingTableModel.sorted(Array(names.globals)),
            mutableGlobals: CouplingTableModel.sorted(Array(names.mutableGlobals)),
            statics: CouplingTableModel.sorted(Array(names.statics)),
            mutableStatics: CouplingTableModel.sorted(Array(names.mutableStatics)),
            singletons: CouplingTableModel.sorted(Array(names.singletons))
        )
    }

    /// Adds `reference` to the lists it belongs to.
    private static func add(_ reference: Reference, to names: inout Names) {
        switch reference {
        case .enumCase, .local, .metatype:
            return

        case let .global(name, storage):
            names.globals.insert(name)
            if storage == .variable {
                names.mutableGlobals.insert(name)
            }

        case let .moduleStatic(type, name, storage, isInstance):
            let path = "\(type).\(name)"
            names.statics.insert(path)
            if storage == .variable {
                names.mutableStatics.insert(path)
            }
            if isInstance, storage != .computed {
                names.singletons.insert(path)
            }

        case let .vendorStatic(type, name):
            if singletonNames.contains(name) {
                names.singletons.insert("\(type).\(name)")
            }
        }
    }
}
