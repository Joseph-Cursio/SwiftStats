//
//  FunctionBodyGen+Pools.swift
//  SwiftStatsCoreTests
//
//  What a drafted body's pieces are picked from: calls of each of the
//  eight receiver kinds, mentions of shared state, a macro, and lines that
//  add no key (`print`, a closure held in a local, an enum pattern, a
//  subscript, an operator). Each piece names the scaffold's lines it needs.
//  Some calls of different kinds share a base name (`tally`), and some of
//  one kind differ by their labels alone, or by their type alone (`init`).
//

@testable import SwiftStatsCore

extension FunctionBodyGen {
    /// A type the scaffold may declare.
    struct ScaffoldType: Sendable {
        /// Its declaration, up to the brace.
        let header: String
        /// Whether `Host` needs it whatever the pieces name.
        let isAlwaysThere: Bool
    }

    /// `Config`'s header.
    private static let config = "enum Config"
    /// `Maker`'s header.
    private static let maker = "enum Maker"
    /// `Part`'s header.
    private static let part = "struct Part"
    /// `Base`'s header.
    private static let base = "class Base"

    /// The scaffold's types, in the order they are declared.
    static let scaffoldTypes = [
        ScaffoldType(header: config, isAlwaysThere: false),
        ScaffoldType(header: "final class Beacon", isAlwaysThere: false),
        ScaffoldType(header: "final class Shifting", isAlwaysThere: false),
        ScaffoldType(header: "struct PartX", isAlwaysThere: false),
        ScaffoldType(header: maker, isAlwaysThere: false),
        ScaffoldType(header: part, isAlwaysThere: true),
        ScaffoldType(header: base, isAlwaysThere: true)
    ]

    /// The scaffold's lines, in the order they are declared.
    static let scaffold = [
        line("", "fixA", "let fixA = 1"),
        line("", "fixB", "let fixB = 2"),
        line("", "moveA", "nonisolated(unsafe) var moveA = 0"),
        line("", "moveB", "nonisolated(unsafe) var moveB = 0"),
        line("", "freeA", "func freeA() {}"),
        line("", "freeB", "func freeB() {}"),
        line("", "freeC", "func freeC(_ body: () -> Void) {}"),
        line("", "Handler", "typealias Handler = () -> Void"),
        line(config, "Config.alpha", "static let alpha = 1"),
        line(config, "Config.beta", "static let beta = 1"),
        line(config, "Config.delta", "nonisolated(unsafe) static var delta = 2"),
        line(config, "Config.worked", "static var worked: Int { 3 }"),
        line("final class Beacon", "Beacon.shared", "static let shared = Beacon()"),
        line("final class Shifting", "Shifting.shared", "nonisolated(unsafe) static var shared = Shifting()"),
        line("struct PartX", "PartX", "let size = 1"),
        line(maker, "Maker.makeA", "static func makeA() {}"),
        line(maker, "Maker.makeB", "static func makeB() {}"),
        line(maker, "Maker.tally", "static func tally() {}"),
        line(part, "Part.partA", "func partA() {}"),
        line(part, "Part.partB", "func partB() {}"),
        line(part, "Part.partC", "func partC() {}"),
        line(part, "Part.tally", "func tally() {}"),
        line(base, "Base.upA", "func upA() {}"),
        line(base, "Base.upB", "func upB() {}"),
        line(base, "Base.upC", "func upC() {}"),
        line(base, "Base.tally", "func tally() {}")
    ]

    /// `Host`'s header and its own members, which no draw changes.
    static let hostHeader = [
        "final class Host: Base {", "let item = Part()", "func ownA() {}", "func ownB() {}"
    ]
    /// A stored property whose initial value SwiftCodeMetrics scores: a
    /// closure with a decision in it. SwiftStats has no record of it.
    static let scoredInitialValue = "let made: Int = { Bool.random() ? 1 : 2 }()"
    /// A function in a macro's arguments, which SwiftStats has no record of.
    static let macroFunction = "#Probe { func hidden() {} }"
    /// The body of the function on the first line.
    static let firstLinePiece = call("freeA()", .moduleFunction, "freeA", [], ["freeA"])

    /// Calls on `self`: written, left out, with an argument, and of an
    /// inherited member.
    static let selfCalls = [
        call("self.ownA()", .onSelf, "ownA", [], []),
        call("ownB()", .onSelf, "ownB", [], []),
        call("ownB(1)", .onSelf, "ownB", ["_"], []),
        call("upC()", .onSelf, "upC", [], ["Base.upC"])
    ]
    /// Calls on `super`.
    static let superCalls = [
        call("super.upA()", .onSuper, "upA", [], ["Base.upA"]),
        call("super.upB()", .onSuper, "upB", [], ["Base.upB"]),
        call("super.tally()", .onSuper, "tally", [], ["Base.tally"])
    ]
    /// Calls on a type, and of its initialiser.
    static let typeCalls = [
        call("Maker.makeA()", .type("Maker"), "makeA", [], ["Maker.makeA"]),
        call("Maker.makeB()", .type("Maker"), "makeB", [], ["Maker.makeB"]),
        call("Maker.tally()", .type("Maker"), "tally", [], ["Maker.tally"]),
        call("_ = PartX()", .initializer(type: "PartX"), "", [], ["PartX"]),
        call("_ = Part.init()", .type("Part"), "init", [], [])
    ]
    /// Calls of the module's functions, one with a closure behind it.
    static let freeCalls = [
        call("freeA()", .moduleFunction, "freeA", [], ["freeA"]),
        call("freeB()", .moduleFunction, "freeB", [], ["freeB"]),
        FunctionBodyDraft.Piece(
            text: "freeC { ownB() }",
            statements: [
                .call(FunctionBodyModel.Call(
                    receiver: .moduleFunction,
                    name: "freeC",
                    labels: [],
                    trailing: ["_"],
                    contents: [.closure(selfCalls[1].statements)]
                ))
            ],
            needs: ["freeC"]
        )
    ]
    /// Calls of names nothing in the file declares.
    static let implicitCalls = [
        call("outA()", .unresolved, "outA", [], []),
        call("outB()", .unresolved, "outB", [], []),
        call("outC()", .unresolved, "outC", [], []),
        call("outC(size: 1)", .unresolved, "outC", ["size"], [])
    ]
    /// Calls of implicit members.
    static let implicitMemberCalls = [
        call("_ = .pickA()", .implicitMember, "pickA", [], []),
        call("_ = .pickB()", .implicitMember, "pickB", [], []),
        call("_ = .tally()", .implicitMember, "tally", [], [])
    ]
    /// Calls on a call's result.
    static let chainedCalls = ["chainA", "chainB", "tally"].map { name in
        call("freeA().\(name)()", .call(plainCall(.moduleFunction, "freeA", [])), name, [], ["freeA"])
    }
    /// Calls on a value whose type syntax can't tell.
    static let valueCalls = [
        call("item.partA()", .expression([]), "partA", [], ["Part.partA"]),
        call("item.partB()", .expression([]), "partB", [], ["Part.partB"]),
        call("item.partC()", .expression([]), "partC", [], ["Part.partC"]),
        call("item.tally()", .expression([]), "tally", [], ["Part.tally"]),
        call("item.partA(1)", .expression([]), "partA", ["_"], ["Part.partA"])
    ]

    /// Mentions of shared state, read and written.
    static let mentions = [
        mention("_ = fixA", .global(name: "fixA", storage: .constant), ["fixA"]),
        mention("_ = fixB", .global(name: "fixB", storage: .constant), ["fixB"]),
        mention("moveA += 1", .global(name: "moveA", storage: .variable), ["moveA"]),
        mention("moveB = 2", .global(name: "moveB", storage: .variable), ["moveB"]),
        configMention("_ = Config.alpha", "alpha", .constant),
        configMention("_ = Config.beta", "beta", .constant),
        configMention("Config.delta = 1", "delta", .variable),
        configMention("_ = Config.worked", "worked", .computed),
        mention(
            "_ = Beacon.shared",
            .moduleStatic(type: "Beacon", name: "shared", storage: .constant, isInstance: true),
            ["Beacon.shared"]
        ),
        mention(
            "_ = Shifting.shared",
            .moduleStatic(type: "Shifting", name: "shared", storage: .variable, isInstance: true),
            ["Shifting.shared"]
        ),
        mention("_ = Vendor.standard", .vendorStatic(type: "Vendor", name: "standard"), [])
    ]

    /// Lines with a call, or what looks like one, that is no key.
    static let keylessCalls = [
        call("print(1)", .platformFunction, "print", ["_"], []),
        FunctionBodyDraft.Piece(
            text: "let block = {}; block()",
            statements: [.closure([]), .call(plainCall(.scoped, "block", []))],
            needs: []
        ),
        FunctionBodyDraft.Piece(
            text: "if case .foo(let bound) = item { _ = bound }",
            statements: [
                .pattern([.call(plainCall(.implicitMember, "foo", ["_"]))]),
                .reference(.local(name: "bound"))
            ],
            needs: []
        )
    ]

    /// Lines with no call: a subscript, an operator, a macro.
    static let otherLines = [
        FunctionBodyDraft.Piece(text: "_ = item[0]", statements: [], needs: []),
        FunctionBodyDraft.Piece(text: "_ = 1 + 2", statements: [], needs: []),
        FunctionBodyDraft.Piece(text: "_ = #line", statements: [.macro([])], needs: [])
    ]

    /// The parameters' types: `Int` alone first, the only one that adds to
    /// no count.
    static let parameterTexts = [
        parameter("Int", .plain, isDefaulted: false),
        parameter("Int = 1", .plain, isDefaulted: true),
        FunctionBodyDraft.ParameterText(
            text: "Int...",
            parameter: .init(isDefaulted: false, isVariadic: true, isInOut: false, type: .plain),
            needs: []
        ),
        FunctionBodyDraft.ParameterText(
            text: "inout Int",
            parameter: .init(isDefaulted: false, isVariadic: false, isInOut: true, type: .plain),
            needs: []
        ),
        parameter("() -> Void", .function, isDefaulted: false),
        parameter("@escaping () -> Void", .escaping(.function), isDefaulted: false),
        parameter("(() -> Void)? = nil", .optional(.parenthesised(.function)), isDefaulted: true),
        parameter("Handler", .alias(.function), isDefaulted: false),
        parameter("Handler?", .optional(.alias(.function)), isDefaulted: false)
    ]

    /// A line of the scaffold in the type `owner`, or in the file.
    private static func line(_ owner: String, _ name: String, _ text: String) -> FunctionBodyDraft.ScaffoldLine {
        FunctionBodyDraft.ScaffoldLine(owner: owner, name: name, text: text)
    }

    /// The call `name(…)` on `receiver`, with nothing in its arguments.
    private static func plainCall(
        _ receiver: FunctionBodyModel.Receiver,
        _ name: String,
        _ labels: [String]
    ) -> FunctionBodyModel.Call {
        FunctionBodyModel.Call(receiver: receiver, name: name, labels: labels, trailing: [], contents: [])
    }

    /// The piece `text` that is that call.
    private static func call(
        _ text: String,
        _ receiver: FunctionBodyModel.Receiver,
        _ name: String,
        _ labels: [String],
        _ needs: [String]
    ) -> FunctionBodyDraft.Piece {
        FunctionBodyDraft.Piece(text: text, statements: [.call(plainCall(receiver, name, labels))], needs: needs)
    }

    /// The piece `text` that mentions `reference`.
    private static func mention(
        _ text: String,
        _ reference: FunctionBodyModel.Reference,
        _ needs: [String]
    ) -> FunctionBodyDraft.Piece {
        FunctionBodyDraft.Piece(text: text, statements: [.reference(reference)], needs: needs)
    }

    /// The piece `text` that mentions the static `name` of `Config`.
    private static func configMention(
        _ text: String,
        _ name: String,
        _ storage: FunctionBodyModel.Storage
    ) -> FunctionBodyDraft.Piece {
        mention(
            text,
            .moduleStatic(type: "Config", name: name, storage: storage, isInstance: false),
            ["Config.\(name)"]
        )
    }

    /// The parameter `text` of the type `type`, neither variadic nor
    /// `inout`.
    private static func parameter(
        _ text: String,
        _ type: FunctionBodyModel.ParameterType,
        isDefaulted: Bool
    ) -> FunctionBodyDraft.ParameterText {
        FunctionBodyDraft.ParameterText(
            text: text,
            parameter: .init(isDefaulted: isDefaulted, isVariadic: false, isInOut: false, type: type),
            needs: text.hasPrefix("Handler") ? ["Handler"] : []
        )
    }
}
