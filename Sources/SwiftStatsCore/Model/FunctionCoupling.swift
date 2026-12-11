//
//  FunctionCoupling.swift
//  SwiftStatsCore
//
//  A record's coupling values from SwiftCodeMetrics' module pass (M7b,
//  design §2.1): its fan-out, with the call keys split by receiver kind;
//  the five parameter kinds SwiftStats doesn't count itself; and the
//  shared state its body reaches. A value SwiftCodeMetrics didn't compute
//  is null, never 0: `fanOut` is null unless the status is `computed`,
//  `parameters` when the record has no parameter list (an accessor, whose
//  subscript's parameters are placed on the subscript, top-level code, a
//  `deinit`), and `common` when SwiftCodeMetrics gave none. A subscript
//  with explicit accessors has no SwiftCodeMetrics record of its own; it
//  takes its parameters from its first accessor that carries them, with
//  status `throughAccessors`, and its accessors keep the fan-out and the
//  shared state (design §2.2).
//

/// The coupling values of one record.
public struct FunctionCoupling: Codable, Hashable, Sendable {
    /// Where the values come from, stored as `computed`, `notApplicable`
    /// or `throughAccessors`.
    public enum Status: String, Codable, CaseIterable, Sendable {
        /// SwiftCodeMetrics' module pass computed them for the record.
        case computed
        /// SwiftCodeMetrics records no coupling for the kind (its property
        /// initialisers, which join no record; kept as a defensive value).
        case notApplicable = "notApplicable"
        /// A subscript with explicit accessors, its values placed through
        /// them: its parameters come from its first accessor that carries
        /// them, which keeps the rest (`throughAccessors`).
        case placed = "throughAccessors"
    }

    /// Distinct callees (SwiftCodeMetrics Spec §8.1).
    public struct FanOut: Codable, Hashable, Sendable {
        /// Distinct call keys, excluding implicit-member (`.member(…)`)
        /// and chained (`a.b().c()`) calls.
        public let headline: Int
        /// Distinct implicit-member call keys, counted apart.
        public let implicitMember: Int
        /// Distinct chained call keys, counted apart: they name no new
        /// collaborator.
        public let chained: Int
        /// Distinct callee base names among the headline keys.
        public let distinctBaseNames: Int
        /// Freestanding macro expansions in the body.
        public let macroExpansions: Int
        /// Every call key by its receiver kind, so the eight counts sum to
        /// `headline + implicitMember + chained`.
        public let byReceiver: CallReceivers

        /// Creates fan-out values. Fields are documented on their properties.
        public init(
            headline: Int,
            implicitMember: Int,
            chained: Int,
            distinctBaseNames: Int,
            macroExpansions: Int,
            byReceiver: CallReceivers
        ) {
            self.headline = headline
            self.implicitMember = implicitMember
            self.chained = chained
            self.distinctBaseNames = distinctBaseNames
            self.macroExpansions = macroExpansions
            self.byReceiver = byReceiver
        }
    }

    /// The distinct shared-state names the body reaches (SwiftCodeMetrics
    /// Spec §8.2), each list sorted by `NFC.precedes`. The lists nest as
    /// SwiftCodeMetrics counts them: the mutable globals are among the
    /// globals, and the mutable statics and the module types' singletons
    /// among the statics. Platform singletons (such as
    /// `FileManager.default`) are only in the singletons.
    public struct Common: Codable, Hashable, Sendable {
        /// Module globals.
        public let globals: [String]
        /// Globals declared as stored `var`.
        public let mutableGlobals: [String]
        /// Static properties of module types.
        public let statics: [String]
        /// Statics declared as stored `static var`.
        public let mutableStatics: [String]
        /// Singleton references (`Type.shared`).
        public let singletons: [String]

        /// The number of globals.
        public var globalRefs: Int {
            globals.count
        }

        /// The number of mutable globals.
        public var mutableGlobalRefs: Int {
            mutableGlobals.count
        }

        /// The number of statics.
        public var staticRefs: Int {
            statics.count
        }

        /// The number of mutable statics.
        public var mutableStaticRefs: Int {
            mutableStatics.count
        }

        /// The number of singletons.
        public var singletonRefs: Int {
            singletons.count
        }

        /// Creates the lists. Fields are documented on their properties.
        public init(
            globals: [String],
            mutableGlobals: [String],
            statics: [String],
            mutableStatics: [String],
            singletons: [String]
        ) {
            self.globals = globals
            self.mutableGlobals = mutableGlobals
            self.statics = statics
            self.mutableStatics = mutableStatics
            self.singletons = singletons
        }
    }

    /// Where the values come from.
    public let status: Status
    /// Fan-out; nil unless `status` is `computed`.
    public let fanOut: FanOut?
    /// The parameter kinds; nil when the record has no parameter list of
    /// its own (an accessor, top-level code, a `deinit`).
    public let parameters: ParameterKinds?
    /// The shared state the body reaches; nil when SwiftCodeMetrics gave
    /// none, and for a subscript whose accessors hold it.
    public let common: Common?

    /// Creates the values. Fields are documented on their properties.
    public init(status: Status, fanOut: FanOut?, parameters: ParameterKinds?, common: Common?) {
        self.status = status
        self.fanOut = fanOut
        self.parameters = parameters
        self.common = common
    }
}
