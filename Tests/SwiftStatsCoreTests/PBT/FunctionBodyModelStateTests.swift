//
//  FunctionBodyModelStateTests.swift
//  SwiftStatsCoreTests
//
//  `FunctionBodyModel`'s shared-state lists and parameter counts on
//  functions worked by hand from SwiftCodeMetrics' Spec 8.2 and 8.3 and
//  section 2.2 of the M7b design. Each draft's source is in the comment
//  beside it. Its author had not read SwiftCodeMetrics' sources.
//

@testable import SwiftStatsCore
import Testing

/// The body model's lists and parameter counts on drafts worked by hand.
@Suite("Function body model, state and parameters")
struct FunctionBodyModelStateTests {
    /// A mention of a drafted body.
    private typealias Reference = FunctionBodyModel.Reference
    /// A drafted parameter's type.
    private typealias ParameterType = FunctionBodyModel.ParameterType

    /// What a drafted parameter has beside its type.
    private enum Trait {
        /// A default value.
        case defaulted
        /// An `inout`.
        case inOut
        /// A `...`.
        case variadic
    }

    /// A parameter of `type` with `traits`.
    private static func parameter(_ type: ParameterType, _ traits: Set<Trait>) -> FunctionBodyModel.Parameter {
        FunctionBodyModel.Parameter(
            isDefaulted: traits.contains(.defaulted),
            isVariadic: traits.contains(.variadic),
            isInOut: traits.contains(.inOut),
            type: type
        )
    }

    /// The five lists of a body that makes `references`, in the table's order.
    private static func lists(_ references: [Reference]) -> [[String]] {
        let body = references.map { FunctionBodyModel.Statement.reference($0) }
        guard let common = FunctionBodyModel.coupling(of: body, parameters: .absent).common else {
            return []
        }
        return [common.globals, common.mutableGlobals, common.statics, common.mutableStatics, common.singletons]
    }

    /// The counts of one parameter of `type` and nothing else: whether it
    /// is a closure, and an escaping one.
    private static func closures(_ type: ParameterType) -> [Int] {
        let parameter = Self.parameter(type, [])
        guard let counts = FunctionBodyModel.counts(of: .listed([parameter])) else {
            return []
        }
        return [counts.closure, counts.escapingClosure]
    }

    @Test("A global is mutable when it is a stored var")
    func globals() {
        // let limit = 1; var total = 0; var size: Int { 1 }
        #expect(Self.lists([
            .global(name: "total", storage: .variable),
            .global(name: "size", storage: .computed),
            .global(name: "limit", storage: .constant)
        ]) == [["limit", "size", "total"], ["total"], [], [], []])
    }

    @Test("A static is mutable when it is a stored static var")
    func statics() {
        // enum Config { static let alpha = 1; static var beta = 1; static var gamma: Int { 1 } }
        #expect(Self.lists([
            .moduleStatic(type: "Config", name: "gamma", storage: .computed, isInstance: false),
            .moduleStatic(type: "Config", name: "beta", storage: .variable, isInstance: false),
            .moduleStatic(type: "Config", name: "alpha", storage: .constant, isInstance: false)
        ]) == [[], [], ["Config.alpha", "Config.beta", "Config.gamma"], ["Config.beta"], []])
    }

    @Test("A module's singleton is stored and is a static too")
    func moduleSingletons() {
        // final class Client { static let one = Client(); static var two = Client()
        //                      static var fresh: Client { Client() }; static let shared = 1 }
        #expect(Self.lists([
            .moduleStatic(type: "Client", name: "one", storage: .constant, isInstance: true),
            .moduleStatic(type: "Client", name: "two", storage: .variable, isInstance: true),
            .moduleStatic(type: "Client", name: "fresh", storage: .computed, isInstance: true),
            .moduleStatic(type: "Client", name: "shared", storage: .constant, isInstance: false)
        ]) == [
            [],
            [],
            ["Client.fresh", "Client.one", "Client.shared", "Client.two"],
            ["Client.two"],
            ["Client.one", "Client.two"]
        ])
    }

    @Test("An outside type's static is a singleton by its name, and no static")
    func vendorSingletons() {
        let names = ["shared", "default", "standard", "current", "main", "other"]
        #expect(Self.lists(names.map { .vendorStatic(type: "Vendor", name: $0) }) == [
            [],
            [],
            [],
            [],
            ["Vendor.current", "Vendor.default", "Vendor.main", "Vendor.shared", "Vendor.standard"]
        ])
    }

    @Test("A name is listed once, and what isn't shared state never")
    func distinctNames() {
        #expect(Self.lists([
            .global(name: "limit", storage: .constant),
            .global(name: "limit", storage: .constant),
            .local(name: "value"),
            .enumCase(type: "Endpoint", name: "main"),
            .metatype(type: "Config")
        ]) == [["limit"], [], [], [], []])
    }

    @Test("A body that reaches nothing has empty lists and zeros, not nil")
    func emptyBody() {
        let coupling = FunctionBodyModel.coupling(of: [], parameters: .listed([]))
        #expect(coupling.status == .computed)
        #expect(coupling.fanOut?.headline == 0)
        #expect(coupling.common?.statics.isEmpty == true)
        let none = ParameterKinds(defaulted: 0, variadic: 0, inOut: 0, closure: 0, escapingClosure: 0)
        #expect(coupling.parameters == none)
        #expect(FunctionBodyModel.coupling(of: [], parameters: .absent).parameters == nil)
    }

    @Test("Each parameter kind is counted, one parameter in several")
    func parameterKinds() {
        // func run(_ one: Int = 1, _ two: Int..., _ three: inout Int,
        //          _ four: () -> Void, _ five: @escaping () -> Void = {}, _ six: Int = 1)
        let parameters = [
            Self.parameter(.plain, [.defaulted]),
            Self.parameter(.plain, [.variadic]),
            Self.parameter(.plain, [.inOut]),
            Self.parameter(.function, []),
            Self.parameter(.escaping(.function), [.defaulted]),
            Self.parameter(.plain, [.defaulted])
        ]
        let wanted = ParameterKinds(defaulted: 3, variadic: 1, inOut: 1, closure: 2, escapingClosure: 1)
        #expect(FunctionBodyModel.counts(of: .listed(parameters)) == wanted)
    }

    @Test("A closure is seen through what is taken off it")
    func closureTypes() {
        #expect(Self.closures(.plain) == [0, 0]) // Int, [() -> Void], (() -> Void, Int)
        #expect(Self.closures(.optional(.plain)) == [0, 0]) // Int?
        #expect(Self.closures(.function) == [1, 0]) // () -> Int?
        #expect(Self.closures(.parenthesised(.function)) == [1, 0]) // (() -> Void)
        #expect(Self.closures(.attributed(.function)) == [1, 0]) // @autoclosure () -> Bool
        #expect(Self.closures(.escaping(.attributed(.function))) == [1, 1]) // @escaping @Sendable () -> Void
        #expect(Self.closures(.optional(.parenthesised(.function))) == [1, 1]) // (() -> Void)?
        #expect(Self.closures(.alias(.function)) == [1, 0]) // Handler
        #expect(Self.closures(.escaping(.alias(.function))) == [1, 1]) // @escaping Handler
        #expect(Self.closures(.optional(.alias(.function))) == [1, 1]) // Handler?
        #expect(Self.closures(.alias(.optional(.function))) == [1, 1]) // MaybeHandler
        #expect(Self.closures(.alias(.plain)) == [0, 0]) // Count
    }

    @Test("A variadic closure is a closure that doesn't escape by the words")
    func variadicClosure() {
        // func run(_ steps: (() -> Void)...)
        let steps = Self.parameter(.parenthesised(.function), [.variadic])
        let wanted = ParameterKinds(defaulted: 0, variadic: 1, inOut: 0, closure: 1, escapingClosure: 0)
        #expect(FunctionBodyModel.counts(of: .listed([steps])) == wanted)
    }

    @Test("A subscript with explicit accessors keeps its counts alone")
    func subscriptThroughAccessors() {
        // subscript(index: Int = 0) -> Int { get { touch() } set { touch() } }
        let index = Self.parameter(.plain, [.defaulted])
        let wanted = FunctionCoupling(
            status: .placed,
            fanOut: nil,
            parameters: ParameterKinds(defaulted: 1, variadic: 0, inOut: 0, closure: 0, escapingClosure: 0),
            common: nil
        )
        #expect(FunctionBodyModel.couplingThroughAccessors(parameters: .listed([index])) == wanted)
    }
}
