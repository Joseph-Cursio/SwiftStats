//
//  FunctionBodyModelTests.swift
//  SwiftStatsCoreTests
//
//  `FunctionBodyModel`'s fan-out on bodies worked by hand from
//  SwiftCodeMetrics' Spec 7.5, 8.1 and 12.4: one call of each receiver
//  kind, repeated keys, what is left out, and the cases where two readings
//  differ. Each body's source is in the comment beside it. Its author had
//  not read SwiftCodeMetrics' sources.
//

@testable import SwiftStatsCore
import Testing

/// The body model's fan-out on bodies worked by hand.
@Suite("Function body model")
struct FunctionBodyModelTests {
    /// A statement of a drafted body.
    private typealias Statement = FunctionBodyModel.Statement
    /// What a drafted call is made on.
    private typealias Receiver = FunctionBodyModel.Receiver

    /// The call `name(…)` on `receiver`, with nothing in its arguments.
    private static func plainCall(
        _ receiver: Receiver,
        _ name: String,
        _ labels: [String]
    ) -> FunctionBodyModel.Call {
        FunctionBodyModel.Call(receiver: receiver, name: name, labels: labels, trailing: [], contents: [])
    }

    /// The statement that is that call.
    private static func call(_ receiver: Receiver, _ name: String, _ labels: [String]) -> Statement {
        .call(plainCall(receiver, name, labels))
    }

    /// The fan-out of `body`, a list: headline, implicit members, chained,
    /// base names, macros.
    private static func totals(_ body: [Statement]) -> [Int] {
        guard let fanOut = FunctionBodyModel.coupling(of: body, parameters: .absent).fanOut else {
            return []
        }
        return [
            fanOut.headline, fanOut.implicitMember, fanOut.chained, fanOut.distinctBaseNames, fanOut.macroExpansions
        ]
    }

    /// The keys of `body` by receiver kind, a list in the table's order.
    private static func kinds(_ body: [Statement]) -> [Int] {
        guard let kinds = FunctionBodyModel.coupling(of: body, parameters: .absent).fanOut?.byReceiver else {
            return []
        }
        return [
            kinds.onSelf, kinds.onSuper, kinds.type, kinds.free,
            kinds.implicit, kinds.implicitMember, kinds.chain, kinds.unknown
        ]
    }

    @Test("One call of each receiver kind is one key of that kind")
    func eachReceiverKind() {
        let make = Self.plainCall(.moduleFunction, "make", [])
        let body = [
            Self.call(.onSelf, "touch", []), // self.touch()
            Self.call(.onSuper, "touch", []), // super.touch()
            Self.call(.type("Config"), "reset", []), // Config.reset()
            Self.call(.platformFunction, "max", ["_", "_"]), // max(1, 2)
            Self.call(.unresolved, "summary", []), // summary()
            Self.call(.implicitMember, "currency", ["code"]), // .currency(code: "EUR")
            Self.call(.call(make), "run", []), // make().run()
            Self.call(.expression([]), "append", ["_"]) // list.append(1)
        ]
        // `make()` is a second free key.
        #expect(Self.kinds(body) == [1, 1, 1, 2, 1, 1, 1, 1])
        // Headline: touch twice, reset, max, make, summary, append; the two
        // `touch` have one base name.
        #expect(Self.totals(body) == [7, 1, 1, 6, 0])
    }

    @Test("A key called twice counts once, and labels tell two keys apart")
    func repeatedKeys() {
        // touch(); self.touch()
        let twice = [Self.call(.onSelf, "touch", []), Self.call(.onSelf, "touch", [])]
        #expect(Self.kinds(twice) == [1, 0, 0, 0, 0, 0, 0, 0])
        // touch(); touch(1); touch(at: 1): three keys, one base name.
        let labelled = [
            Self.call(.onSelf, "touch", []),
            Self.call(.onSelf, "touch", ["_"]),
            Self.call(.onSelf, "touch", ["at"])
        ]
        #expect(Self.totals(labelled) == [3, 0, 0, 1, 0])
        // first.append(1); second.append(1): `?` doesn't say whose.
        let merged = [
            Self.call(.expression([]), "append", ["_"]),
            Self.call(.expression([.reference(.local(name: "second"))]), "append", ["_"])
        ]
        #expect(Self.totals(merged) == [1, 0, 0, 1, 0])
    }

    @Test("A type's initialiser is one key however it is spelled")
    func initialiserKeys() {
        // Config(); Config.init()
        let one = [Self.call(.initializer(type: "Config"), "", []), Self.call(.type("Config"), "init", [])]
        #expect(Self.totals(one) == [1, 0, 0, 1, 0])
        // Config(); Other(): two keys, by their types, and one base name.
        let two = [
            Self.call(.initializer(type: "Config"), "", []),
            Self.call(.initializer(type: "Other"), "", [])
        ]
        #expect(Self.totals(two) == [2, 0, 0, 1, 0])
        #expect(Self.kinds(two) == [0, 0, 2, 0, 0, 0, 0, 0])
    }

    @Test("A chain adds a key for each call, and only its first is a headline's")
    func chains() {
        // freeA().chainA().chainB()
        let first = Self.plainCall(.moduleFunction, "freeA", [])
        let second = Self.plainCall(.call(first), "chainA", [])
        let body = [Self.call(.call(second), "chainB", [])]
        #expect(Self.kinds(body) == [0, 0, 0, 1, 0, 0, 2, 0])
        #expect(Self.totals(body) == [1, 0, 2, 1, 0])
        // print().run(): the first call is left out, and is a call still.
        let onDiagnostic = [Self.call(.call(Self.plainCall(.platformFunction, "print", [])), "run", [])]
        #expect(Self.totals(onDiagnostic) == [0, 0, 1, 0, 0])
    }

    @Test("Implicit members and chained calls add no base name")
    func baseNamesAreTheHeadlines() {
        // .alert(); make().alert()
        let make = Self.plainCall(.moduleFunction, "make", [])
        let body = [Self.call(.implicitMember, "alert", []), Self.call(.call(make), "alert", [])]
        #expect(Self.totals(body) == [1, 1, 1, 1, 0])
    }

    @Test("Trailing closures add their labels, and their calls are the function's")
    func trailingClosures() {
        // run(1) { touch() } onEnd: { touch() }
        let touch = Self.call(.onSelf, "touch", [])
        let call = FunctionBodyModel.Call(
            receiver: .moduleFunction,
            name: "run",
            labels: ["_"],
            trailing: ["_", "onEnd"],
            contents: [.closure([touch]), .closure([touch])]
        )
        let written = FunctionBodyModel.CallKey(
            kind: "free",
            type: nil,
            baseName: "run",
            labels: ["_", "_", "onEnd"]
        )
        #expect(FunctionBodyModel.key(of: call) == written)
        #expect(Self.kinds([.call(call)]) == [1, 0, 0, 1, 0, 0, 0, 0])
    }

    @Test("Diagnostics and calls of a local add nothing but what they hold")
    func excludedCalls() {
        let touch = Self.call(.onSelf, "touch", [])
        // print(touch()); handler(touch())
        let body: [Statement] = [
            .call(.init(receiver: .platformFunction, name: "print", labels: ["_"], trailing: [], contents: [touch])),
            .call(.init(receiver: .scoped, name: "handler", labels: ["_"], trailing: [], contents: [touch]))
        ]
        #expect(Self.kinds(body) == [1, 0, 0, 0, 0, 0, 0, 0])
        // A module's own `dump` is a collaborator, and so is a member `print`.
        let declared = [Self.call(.moduleFunction, "dump", ["_"]), Self.call(.onSelf, "print", ["_"])]
        #expect(Self.kinds(declared) == [1, 0, 0, 1, 0, 0, 0, 0])
    }

    @Test("A nested function's body is its own record")
    func nestedFunction() {
        // func inner() { #log(count); touch() }; inner()
        let body: [Statement] = [
            .nestedFunction([
                .macro([.reference(.global(name: "count", storage: .variable))]),
                Self.call(.onSelf, "touch", [])
            ]),
            Self.call(.scoped, "inner", [])
        ]
        #expect(Self.totals(body) == [0, 0, 0, 0, 0])
        #expect(FunctionBodyModel.coupling(of: body, parameters: .absent).common?.globals.isEmpty == true)
    }

    @Test("Macros are counted each time, and what they hold is walked")
    func macros() {
        // #expect(touch()); #expect(touch()); #outer(#inner())
        let expect = Statement.macro([Self.call(.onSelf, "touch", [])])
        #expect(Self.totals([expect, expect, .macro([.macro([])])]) == [1, 0, 0, 1, 4])
    }

    @Test("A call in a pattern calls nothing, with what it holds")
    func patterns() {
        // case .some(.edit(touch())), with a global and a macro in it
        let inner = FunctionBodyModel.Call(
            receiver: .implicitMember,
            name: "some",
            labels: ["_"],
            trailing: [],
            contents: [
                Self.call(.onSelf, "touch", []),
                .reference(.global(name: "count", storage: .variable)),
                .macro([Self.call(.onSelf, "touch", [])])
            ]
        )
        let body: [Statement] = [.pattern([.call(inner)])]
        #expect(Self.totals(body) == [0, 0, 0, 0, 1])
        #expect(FunctionBodyModel.coupling(of: body, parameters: .absent).common?.globals == ["count"])
        // The same call after the pattern is one.
        #expect(Self.totals(body + [Self.call(.onSelf, "touch", [])]) == [1, 0, 0, 1, 1])
    }

    @Test("The Spec's worked example gives the Spec's numbers")
    func specExample() {
        let shared = FunctionBodyModel.Reference.moduleStatic(
            type: "APIClient",
            name: "shared",
            storage: .constant,
            isInstance: true
        )
        let body: [Statement] = [
            // requestCount += 1
            .reference(.global(name: "requestCount", storage: .variable)),
            // URLRequest(url: Endpoint.profile.url)
            .call(.init(
                receiver: .initializer(type: "URLRequest"),
                name: "",
                labels: ["url"],
                trailing: [],
                contents: [.reference(.enumCase(type: "Endpoint", name: "profile"))]
            )),
            // request.timeoutInterval = defaultTimeout
            .reference(.local(name: "request")),
            .reference(.global(name: "defaultTimeout", storage: .constant)),
            // APIClient.verbose
            .reference(.moduleStatic(type: "APIClient", name: "verbose", storage: .variable, isInstance: false)),
            Self.call(.platformFunction, "print", ["_"]),
            // APIClient.shared.send(request)
            Self.call(.expression([.reference(shared)]), "send", ["_"]),
            // JSONDecoder().decode(Profile.self, from: data)
            .call(.init(
                receiver: .call(Self.plainCall(.initializer(type: "JSONDecoder"), "", [])),
                name: "decode",
                labels: ["_", "from"],
                trailing: [],
                contents: [.reference(.metatype(type: "Profile"))]
            ))
        ]
        // URLRequest.init(url:), ?.send(_:), JSONDecoder.init(); chain.decode(_:from:)
        #expect(Self.totals(body) == [3, 0, 1, 2, 0])
        #expect(Self.kinds(body) == [0, 0, 2, 0, 0, 0, 1, 1])
        let wanted = FunctionCoupling.Common(
            globals: ["defaultTimeout", "requestCount"],
            mutableGlobals: ["requestCount"],
            statics: ["APIClient.shared", "APIClient.verbose"],
            mutableStatics: ["APIClient.verbose"],
            singletons: ["APIClient.shared"]
        )
        #expect(FunctionBodyModel.coupling(of: body, parameters: .absent).common == wanted)
    }
}
