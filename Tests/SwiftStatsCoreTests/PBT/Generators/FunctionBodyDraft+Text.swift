//
//  FunctionBodyDraft+Text.swift
//  SwiftStatsCoreTests
//
//  Writes a drafted file: the function on its first line, the scaffold's
//  lines that some piece names and one that none does, `Host` with its own
//  fixed members and then the drawn ones, and what stands after it. Beside
//  the text it lists the functions the file declares, in source order, and
//  the lines they can start on, so a check needs no parser to find them.
//

@testable import SwiftStatsCore

extension FunctionBodyDraft {
    /// The file and what it declares.
    struct Rendered: Sendable {
        /// The text, without the byte order mark.
        let text: String
        /// The line of the first drawn member, 1-based.
        let firstMemberLine: Int
        /// The functions on the first line and among the drawn members, in
        /// source order.
        let drafted: [Drafted]
        /// The line a macro's arguments hold a function on, nil for none.
        let macroLine: Int?
    }

    /// A byte order mark's three bytes.
    static let byteOrderMark = Array("\u{FEFF}".utf8)
    /// The first parameter of every `init` and subscript.
    static let tagParameter = FunctionBodyModel.Parameter(
        isDefaulted: false,
        isVariadic: false,
        isInOut: false,
        type: .plain
    )

    /// The function on the first line, when there is one.
    static let first = Drafted(
        kind: .function,
        name: "first",
        accessorKind: nil,
        body: FunctionBodyGen.firstLinePiece.statements,
        parameters: .listed([]),
        isPlaced: false
    )

    /// The scaffold's lines the file names, by name.
    var named: Set<String> {
        let onFirstLine = opening == .scaffold ? [] : FunctionBodyGen.firstLinePiece.needs
        let inMembers = members.flatMap { member in
            member.bodies.flatMap { $0.flatMap(\.needs) } + member.namedParameters.flatMap(\.needs)
        }
        return Set(onFirstLine + inMembers)
    }

    /// The file's bytes.
    var bytes: [UInt8] {
        (opening == .markedFunction ? Self.byteOrderMark : []) + Array(rendered.text.utf8)
    }

    /// The scaffold: the file's own lines, then each type's header with its
    /// lines in it.
    private var scaffold: [String] {
        let used = named
        let unnamed = FunctionBodyGen.scaffold.filter { used.contains($0.name) == false }
        let extra = unnamed.isEmpty ? nil : unnamed[decoy % unnamed.count].name
        let kept = FunctionBodyGen.scaffold.filter { used.contains($0.name) || $0.name == extra }
        let types = FunctionBodyGen.scaffoldTypes.flatMap { type -> [String] in
            let lines = kept.filter { $0.owner == type.header }.map(\.text)
            return lines.isEmpty && type.isAlwaysThere == false ? [] : ["\(type.header) {"] + lines + ["}"]
        }
        return kept.filter(\.owner.isEmpty).map(\.text) + types
    }

    /// The file and what it declares.
    var rendered: Rendered {
        var lines = opening == .scaffold ? [] : ["func first() { \(FunctionBodyGen.firstLinePiece.text) }"]
        var drafted = opening == .scaffold ? [] : [Self.first]
        lines += scaffold + FunctionBodyGen.hostHeader
        let firstMemberLine = lines.count + 1
        for (place, member) in members.enumerated() {
            let written = member.written(at: place)
            lines += written.lines
            drafted += written.drafted
        }
        lines += (hasInitialValue ? [FunctionBodyGen.scoredInitialValue] : []) + ["}"]
        if hasMacroFunction {
            lines.append(FunctionBodyGen.macroFunction)
        }
        return Rendered(
            text: lines.joined(separator: "\n") + "\n",
            firstMemberLine: firstMemberLine,
            drafted: drafted,
            macroLine: hasMacroFunction ? lines.count : nil
        )
    }
}

extension FunctionBodyDraft.Member {
    /// The member's lines and the functions they declare.
    typealias Written = (lines: [String], drafted: [FunctionBodyDraft.Drafted])

    /// The drawn parameters its form writes: a property's and a nesting
    /// function's aren't.
    var namedParameters: [FunctionBodyDraft.ParameterText] {
        form == .property || form == .nestingFunction ? [] : parameters
    }

    /// The parameters after the first, each after a comma.
    private var parameterText: String {
        parameters.enumerated().map { ", more\($0): \($1.text)" }.joined()
    }

    /// The parameters of an `init` or a subscript.
    private var tagged: [FunctionBodyModel.Parameter] {
        [FunctionBodyDraft.tagParameter] + parameters.map(\.parameter)
    }

    /// What a body's pieces are to the model.
    private static func statements(_ body: [FunctionBodyDraft.Piece]) -> [FunctionBodyModel.Statement] {
        body.flatMap(\.statements)
    }

    /// A function of its own.
    private static func drafted(
        _ kind: FunctionKind,
        _ name: String,
        _ body: [FunctionBodyModel.Statement],
        _ parameters: [FunctionBodyModel.Parameter]
    ) -> FunctionBodyDraft.Drafted {
        FunctionBodyDraft.Drafted(
            kind: kind,
            name: name,
            accessorKind: nil,
            body: body,
            parameters: .listed(parameters),
            isPlaced: false
        )
    }

    /// The member as the `place`th of `Host`'s drawn ones.
    func written(at place: Int) -> Written {
        let texts = bodies[0].map(\.text)
        let body = Self.statements(bodies[0])
        let list = parameters.enumerated().map { "more\($0): \($1.text)" }.joined(separator: ", ")
        switch form {
        case .accessorSubscript:
            let subscripted = FunctionBodyDraft.Drafted(
                kind: .subscriptDeclaration,
                name: "subscript",
                accessorKind: nil,
                body: [],
                parameters: .listed(tagged),
                isPlaced: true
            )
            let inside = writtenAccessors(of: "subscript")
            let header = "subscript(tag\(place) tag: Int\(parameterText)) -> Int {"
            return ([header] + inside.lines + ["}"], [subscripted] + inside.drafted)

        case .closureFunction:
            let wrapped: [FunctionBodyModel.Statement] = [.closure(body), .reference(.local(name: "wrapped"))]
            return (
                ["func drawn\(place)(\(list)) {", "let wrapped = {"] + texts + ["}", "_ = wrapped", "}"],
                [Self.drafted(.function, "drawn\(place)", wrapped, parameters.map(\.parameter))]
            )

        case .function:
            return (
                ["func drawn\(place)(\(list)) {"] + texts + ["}"],
                [Self.drafted(.function, "drawn\(place)", body, parameters.map(\.parameter))]
            )

        case .initializer:
            return (
                ["init(tag\(place): Int\(parameterText)) {"] + texts + ["}"],
                [Self.drafted(.initializer, "init", body, tagged)]
            )

        case .nestingFunction:
            return writtenNesting(place)

        case .property:
            let inside = writtenAccessors(of: "prop\(place)")
            return (["var prop\(place): Int {"] + inside.lines + ["}"], inside.drafted)

        case .shorthandSubscript:
            return (
                ["subscript(tag\(place) tag: Int\(parameterText)) -> Int {"] + texts + ["return 1", "}"],
                [Self.drafted(.subscriptDeclaration, "subscript", body, tagged)]
            )
        }
    }

    /// A `func` that holds a nested one between its body and a call of it.
    private func writtenNesting(_ place: Int) -> Written {
        let outer = bodies[0]
        let inner = Self.statements(bodies[1])
        let call = FunctionBodyModel.Call(
            receiver: .scoped,
            name: "nested\(place)",
            labels: [],
            trailing: [],
            contents: []
        )
        let lines = ["func outer\(place)() {"] + outer.map(\.text) + ["func nested\(place)() {"]
            + bodies[1].map(\.text) + ["}", "nested\(place)()", "}"]
        let body = Self.statements(outer) + [.nestedFunction(inner), .call(call)]
        return (
            lines,
            [
                Self.drafted(.function, "outer\(place)", body, []),
                Self.drafted(.function, "nested\(place)", inner, [])
            ]
        )
    }

    /// The accessors of the property or subscript `owner`, on one line or
    /// each on its own.
    private func writtenAccessors(of owner: String) -> Written {
        let drafted = zip(accessors, bodies).map { accessor, body in
            FunctionBodyDraft.Drafted(
                kind: .accessor,
                name: owner,
                accessorKind: accessor,
                body: Self.statements(body),
                parameters: .absent,
                isPlaced: false
            )
        }
        guard isOnOneLine else {
            let lines = zip(accessors, bodies).flatMap { ["\($0) {"] + $1.map(\.text) + ["}"] }
            return (lines, drafted)
        }
        let texts = zip(accessors, bodies).map { "\($0) { \($1.map(\.text).joined(separator: "; ")) }" }
        return ([texts.joined(separator: " ")], drafted)
    }
}
