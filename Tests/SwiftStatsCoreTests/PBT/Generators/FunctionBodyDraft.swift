//
//  FunctionBodyDraft.swift
//  SwiftStatsCoreTests
//
//  A file whose functions' coupling is known from how it was drafted (M7b,
//  design §2.1, §2.2): one class `Host` with up to three members of seven
//  forms, each body a list of pieces from fixed pools
//  (`FunctionBodyGen+Pools`), below a scaffold that declares what those
//  pieces name. A piece holds its text and, beside it, the statements it is
//  to `FunctionBodyModel`, so the expected coupling is read from the
//  drafting, and no source is parsed for it.
//
//  Around `Host` may stand a function on the file's first line, after a
//  byte order mark or without one, a stored property whose initial value
//  SwiftCodeMetrics scores, and a function in a macro's arguments, which
//  SwiftStats has no record of. The file is only parsed, never compiled: an
//  `inout` parameter of a subscript, or one local declared twice, is no
//  error to the parser.
//
//  Left out: a type in brackets in an expression (`[Part]()`), which the
//  words on call keys don't settle.
//

@testable import SwiftStatsCore
import Testing

/// A drafted file, and what each of its functions holds.
struct FunctionBodyDraft: Sendable, CustomTestStringConvertible {
    /// What stands on the file's first line.
    enum Opening: Sendable, CaseIterable {
        /// A function, after a byte order mark.
        case markedFunction
        /// A function, with no mark before it.
        case plainFunction
        /// The scaffold's first line.
        case scaffold
    }

    /// What a member of `Host` is.
    enum Form: Sendable, CaseIterable {
        /// A subscript with one to three explicit accessors.
        case accessorSubscript
        /// A `func` whose calls all stand in a closure.
        case closureFunction
        /// A `func`.
        case function
        /// An `init`.
        case initializer
        /// A `func` that holds and calls a nested `func`.
        case nestingFunction
        /// A computed property's `get` and `set`.
        case property
        /// A subscript whose body is its getter's.
        case shorthandSubscript
    }

    /// A piece of a body: a line, and what it is to the model.
    struct Piece: Sendable {
        /// Its text, one line.
        let text: String
        /// The statements it is.
        let statements: [FunctionBodyModel.Statement]
        /// The scaffold's declarations it names, by `ScaffoldLine.name`.
        let needs: [String]
    }

    /// A line of the scaffold.
    struct ScaffoldLine: Sendable {
        /// The type it stands in, as the type's header; empty for the file.
        let owner: String
        /// What the pieces call it.
        let name: String
        /// Its text.
        let text: String
    }

    /// A parameter's type and default value, and what they are to the model.
    struct ParameterText: Sendable {
        /// Its type and default value.
        let text: String
        /// What the model counts it by.
        let parameter: FunctionBodyModel.Parameter
        /// The scaffold's declarations it names.
        let needs: [String]
    }

    /// A member's decisions.
    struct Member: Sendable {
        /// What it is.
        let form: Form
        /// Its parameters after the first, which tells it from the others.
        let parameters: [ParameterText]
        /// Its accessors, in source order: a subscript's drawn ones, or a
        /// property's two.
        let accessors: [String]
        /// Whether its accessors stand on one line.
        let isOnOneLine: Bool
        /// Its bodies: one, two for a nesting function and its nested one,
        /// or an accessor's each.
        let bodies: [[Piece]]
    }

    /// A function the file declares, as the model takes it.
    struct Drafted: Sendable {
        /// The record's kind.
        let kind: FunctionKind
        /// Its name.
        let name: String
        /// Its accessor kind, nil for anything else.
        let accessorKind: String?
        /// What its body holds; nothing for a subscript with accessors.
        let body: [FunctionBodyModel.Statement]
        /// Its parameters.
        let parameters: FunctionBodyModel.ParameterClause
        /// Whether its coupling comes through its accessors.
        let isPlaced: Bool

        /// The coupling the model gives it.
        var coupling: FunctionCoupling {
            isPlaced
                ? FunctionBodyModel.couplingThroughAccessors(parameters: parameters)
                : FunctionBodyModel.coupling(of: body, parameters: parameters)
        }
    }

    /// What stands on the first line.
    let opening: Opening
    /// `Host`'s drawn members, in source order.
    let members: [Member]
    /// Whether `Host` has a stored property whose initial value scores.
    let hasInitialValue: Bool
    /// Whether a macro's arguments hold a function.
    let hasMacroFunction: Bool
    /// Which of the scaffold's lines no piece names is declared all the
    /// same, by its place among them, taken round.
    let decoy: Int

    /// The file, in ASCII, its lines as they are.
    var testDescription: String {
        let mark = opening == .markedFunction ? "after a byte order mark" : "with no byte order mark"
        return "a file \(mark):\n" + rendered.text.split(separator: "\n", omittingEmptySubsequences: false)
            .map { PBTTrace.ascii(String($0)) }
            .joined(separator: "\n")
    }
}
