//
//  KeyModelGen.swift
//  SwiftStatsCoreTests
//
//  Snippets for the key model property (`KeyModelDraft`): the type at the
//  top or nested, `private` half the time; a member block or an
//  extension, each half the time, with one of four modifiers and a
//  `where` clause half the time; one to three members of the three kinds,
//  with up to two parameters, each with a `where` clause half the time; a
//  clause of one to three requirements, a trailing comma half the time;
//  and the trivia between tokens, a space most often. Every choice
//  shrinks toward the first: a top-level internal type, a member block,
//  one function with no parameters, no clause, single spaces.
//

import PropertyBased

/// Generators of snippets drafted by their declarations.
enum KeyModelGen {
    /// The extension modifiers.
    static let modifiers = ["", "private", "fileprivate", "public"]
    /// The trivia written between tokens, the plainest first.
    static let trivia = [" ", "\n", "  ", " /* c */ ", "\n// c\n", "\t"]
    /// How many trivia a draw holds, used in turn.
    static let triviaCount = 64
    /// How many members a snippet has.
    static let memberCount = 1...3
    /// How many parameters a member has.
    static let parameterCount = 0...2
    /// How many requirements a `where` clause holds.
    static let requirementCount = 1...3
    /// The share of members and extensions with a `where` clause.
    static let whereRate: Float = 0.5
    /// How a parameter's names are written (`KeyModelDraft.Parameter`).
    static let nameForms = 0...KeyModelDraft.Parameter.underscored
    /// Weight of a plain space among the trivia, beside any of them.
    static let spaceWeight = 4.0

    /// A `where` clause, half the time.
    static let whereClause = zip(
        Gen<Int>.value(in: KeyModelDraft.requirements.indices).array(of: requirementCount),
        Gen<Int>.value(in: 0...1)
    )
    .map { requirements, comma in KeyModelDraft.WhereClause(requirements: requirements, trailingComma: comma == 1) }
    .optional(valueRate: whereRate)

    /// A parameter.
    static let parameter = zip(Gen<Int>.value(in: nameForms), Gen<Int>.value(in: KeyModelDraft.types.indices))
        .map { names, type in KeyModelDraft.Parameter(names: names, type: type) }

    /// A member.
    static let member = zip(
        Pick.element(of: [KeyModelDraft.Kind.function, .initializer, .subscriptDeclaration]),
        parameter.array(of: parameterCount),
        Gen<Int>.value(in: KeyModelDraft.returns.indices),
        Gen<Int>.value(in: 0...1),
        whereClause
    )
    .map { kind, parameters, returnType, failable, clause in
        KeyModelDraft.Member(
            kind: kind,
            parameters: parameters,
            returnType: returnType,
            isFailable: failable == 1,
            whereClause: clause
        )
    }

    /// The trivia between tokens: a space most often.
    static let gaps = Gen.frequency(
        (spaceWeight, Gen.always(trivia[0])),
        (1.0, Pick.element(of: trivia))
    )
    .array(of: triviaCount)

    /// A snippet.
    static let snippets = zip(
        Gen<Int>.value(in: 0...1),
        Gen<Int>.value(in: 0...1),
        Gen<Int>.value(in: 0...1),
        Pick.element(of: modifiers),
        whereClause,
        member.array(of: memberCount),
        gaps
    )
    .map { nested, privateType, isExtension, modifier, clause, members, gaps in
        KeyModelDraft(
            isNested: nested == 1,
            isPrivateType: privateType == 1,
            isExtension: isExtension == 1,
            modifier: modifier,
            extensionWhere: clause,
            members: members,
            trivia: gaps
        )
    }
}
