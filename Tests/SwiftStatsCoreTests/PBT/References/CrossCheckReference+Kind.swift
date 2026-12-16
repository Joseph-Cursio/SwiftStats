//
//  CrossCheckReference+Kind.swift
//  SwiftStatsCoreTests
//
//  Design §6.3's fixed kind list, in its order, and §6.6's families and
//  sides, as the reference spells them. Cases are declared alphabetically,
//  as the lint asks. The lists below give the design's order.
//

/// The kinds, families and sides.
extension CrossCheckReference {
    /// A kind of design §6.3's list; the raw value is its JSON name.
    enum Kind: String, CaseIterable, Sendable {
        case attributeName
        case buildConfiguration
        case callableValue
        case crossModule
        case crossModuleCycle
        case extensionPlacement
        case identityShared
        case implicitMemberCase
        case implicitOnly
        case inferredReceiver
        case labels
        case localTypeConstructor
        case localTypePlacement
        case nestedFunctionCall
        case nestingFamily
        case noIndexValue
        case noSyntaxValue
        case overloadMerge
        case ownerlessReferrer
        case pluginTarget
        case qualifierReference
        case receiverSplit
        case reexport
        case signatureExpression
        case systemModule
        case testScope
        case typealiasExpansion
        case unclassified
        case unindexedSymbol

        /// Design §6.3's order: rows 1–28, then `unclassified`.
        static let listOrder: [Self] = [
            .buildConfiguration, .pluginTarget, .noIndexValue, .noSyntaxValue, .identityShared,
            .crossModuleCycle, .crossModule, .systemModule, .reexport, .testScope,
            .extensionPlacement, .nestingFamily, .localTypePlacement, .qualifierReference, .signatureExpression,
            .attributeName, .ownerlessReferrer,
            .nestedFunctionCall, .localTypeConstructor, .labels,
            .inferredReceiver, .implicitMemberCase, .overloadMerge, .receiverSplit, .typealiasExpansion,
            .callableValue, .implicitOnly, .unindexedSymbol,
            .unclassified
        ]

        /// The rows marked "fan-out only", which M7b never produces (design
        /// §6.6's `notProducedInM7b`), in list order.
        static let notProduced: [Self] = [
            .nestedFunctionCall, .localTypeConstructor, .labels, .overloadMerge, .receiverSplit, .callableValue,
            .unindexedSymbol
        ]

        /// The kinds of design §9.1's table that the Coupling fixture
        /// reaches: every row but `noIndexValue` and `noSyntaxValue`, which
        /// hand-built facts reach.
        static let fixtureTable: Set<Self> = [
            .buildConfiguration, .pluginTarget, .identityShared, .crossModuleCycle, .crossModule, .systemModule,
            .reexport, .testScope, .extensionPlacement, .nestingFamily, .localTypePlacement, .qualifierReference,
            .signatureExpression, .attributeName, .ownerlessReferrer, .inferredReceiver, .implicitMemberCase,
            .typealiasExpansion, .implicitOnly
        ]

        /// Its place in the list, from 0.
        var rank: Int {
            Self.listOrder.firstIndex(of: self) ?? Self.listOrder.count
        }

        /// The first of `kinds` in list order; `unclassified` when there
        /// is none.
        static func first(of kinds: [Self]) -> Self {
            kinds.min { $0.rank < $1.rank } ?? .unclassified
        }
    }

    /// A family of items (design §6.6).
    enum Family: String, CaseIterable, Sendable {
        case cycles
        case edges
        case moduleValues
        case modulePairs
        case referrers
        case testModules

        /// Design §6.6's one order.
        static let listOrder: [Self] = [.modulePairs, .moduleValues, .edges, .referrers, .cycles, .testModules]

        /// Its place in the order, from 0.
        var rank: Int {
            Self.listOrder.firstIndex(of: self) ?? Self.listOrder.count
        }
    }

    /// The side an item is on; module value items have none.
    enum Side: String, CaseIterable, Sendable {
        case index
        case syntax

        /// Its place in design §6.7's side order (`index`, `syntax`, none).
        var rank: Int {
            self == .index ? 0 : 1
        }
    }
}
