//
//  MarkdownFunctionName.swift
//  SwiftStatsCore
//
//  Function names in the Markdown reports (PRD §10, issue 183). A function's
//  key holds its whole signature, which can be hundreds of characters. A
//  name longer than 120 is shown by its parameter labels and ends in ` …`,
//  with the first three labels and how many more there are when there are
//  more than five. Each segment of a nested name is shortened by itself, and
//  one that can't be stays as it is. Only a place that shows the function's
//  line shortens its name, since the line then tells overloads apart.
//

import SwiftParser
import SwiftSyntax

/// Shortens function names for Markdown.
enum MarkdownFunctionName {
    /// Characters of the longest name shown whole. At 100, overloads that
    /// differ only in a type, as a syntax visitor's do, would look the same.
    static let limit = 120
    /// The most labels that are all shown.
    private static let mostLabels = 5
    /// The labels shown when there are more.
    private static let listedLabels = 3
    /// What ends a shortened name.
    private static let mark = " …"
    /// How a code span with a shortened name ends: a name that starts with
    /// a backtick has a longer fence and a space before it.
    private static let spanEnds = [" …`", " … ``"]
    /// The separator between a nested name's segments.
    private static let segmentSeparator = " / "
    /// What a report with a shortened name says of it.
    private static let explanation = "A function name ending in `…` is shortened: parameter types, effects and result "
        + "are left out, and `+N more` counts further parameters. The JSON has the whole name."

    /// `name`, a function's key or a part of one, by its parameter labels
    /// when it is longer than `limit`; whole when no part of it is a
    /// function with parameters.
    static func short(_ name: String) -> String {
        guard name.count > limit else {
            return name
        }
        let segments = name.components(separatedBy: segmentSeparator)
        let shortened = segments.map { byLabels($0) ?? $0 }
        return shortened == segments ? name : shortened.joined(separator: segmentSeparator) + mark
    }

    /// The lines that explain shortened names, after a blank one, when
    /// `lines` show such a name; else none.
    static func note(for lines: [String]) -> [String] {
        let isShortened = lines.contains { line in spanEnds.contains { line.contains($0) } }
        return isShortened ? ["", explanation] : []
    }

    /// `segment` with its declaration by its labels; nil when it holds no
    /// function with parameters. A module or type path before the
    /// declaration can hold `::` or parentheses in a constraint, so the
    /// whole segment is tried first, then what follows each `::`.
    private static func byLabels(_ segment: String) -> String? {
        // A sibling's number or a `#if` condition, which isn't part of the
        // declaration.
        let end = segment.range(of: " #")?.lowerBound ?? segment.endIndex
        var start = segment.startIndex
        while true {
            if let text = declaration(segment[start..<end]) {
                return String(segment[..<start]) + text + String(segment[end...])
            }
            guard let separator = segment.range(of: "::", range: start..<end) else {
                return nil
            }
            start = separator.upperBound
        }
    }

    /// The function, initialiser or subscript `text` declares, by its
    /// labels; nil when it declares anything else, doesn't parse, or has no
    /// parameters.
    private static func declaration(_ text: Substring) -> String? {
        // Only a type's members can be initialisers and subscripts.
        let tree = Parser.parse(source: "struct S {\n\(text)\n}")
        guard tree.hasError == false, tree.statements.count == 1,
              let members = tree.statements.first?.item.as(StructDeclSyntax.self)?.memberBlock.members,
              members.count == 1, let member = members.first?.decl else {
            return nil
        }
        if let function = member.as(FunctionDeclSyntax.self) {
            let name = "func " + function.name.text
            return named(name, function.modifiers, function.signature.parameterClause)
        }
        if let initializer = member.as(InitializerDeclSyntax.self) {
            let name = "init" + (initializer.optionalMark?.text ?? "")
            return named(name, initializer.modifiers, initializer.signature.parameterClause)
        }
        if let subscripted = member.as(SubscriptDeclSyntax.self) {
            return named("subscript", subscripted.modifiers, subscripted.parameterClause)
        }
        return nil
    }

    /// `name` after its `modifiers`, with the labels of `clause`; nil
    /// without parameters.
    private static func named(
        _ name: String,
        _ modifiers: DeclModifierListSyntax,
        _ clause: FunctionParameterClauseSyntax
    ) -> String? {
        let labels = clause.parameters.map { $0.firstName.text + ":" }
        guard labels.isEmpty == false else {
            return nil
        }
        let shown = labels.count > mostLabels
            ? labels.prefix(listedLabels) + ["+\(labels.count - listedLabels) more"]
            : labels[...]
        return modifiers.map { $0.trimmedDescription + " " }.joined() + name + "(" + shown.joined() + ")"
    }
}
