//
//  FunctionBodyGen.swift
//  SwiftStatsCoreTests
//
//  Draws files whose functions' coupling is known (`FunctionBodyDraft`):
//  one to three members of `Host`, each of seven forms, with up to four
//  parameters of nine types and bodies of up to 24 pieces picked from the
//  pools, in any order and some twice. A failing file shrinks toward one
//  `func` with no parameter and an empty body.
//
//  The scaffold declares only what the pieces name, and one thing they
//  don't: every declaration costs the measured scan time.
//

import PropertyBased
@testable import SwiftStatsCore

/// Generators of files whose functions' coupling is known.
enum FunctionBodyGen {
    /// The forms, one entry a chance: a subscript through its accessors is
    /// drawn twice as often as another, since three labels need it.
    static let forms: [FunctionBodyDraft.Form] = [
        .function, .initializer, .shorthandSubscript, .accessorSubscript, .accessorSubscript, .property,
        .nestingFunction, .closureFunction
    ]
    /// What the first line holds, one entry a chance.
    static let openings: [FunctionBodyDraft.Opening] = [
        .scaffold, .scaffold, .scaffold, .scaffold, .scaffold, .plainFunction, .plainFunction, .markedFunction,
        .markedFunction, .markedFunction
    ]
    /// Every piece a body is picked from.
    static let pieces = selfCalls + superCalls + typeCalls + freeCalls + implicitCalls + implicitMemberCalls
        + chainedCalls + valueCalls + mentions + keylessCalls + otherLines
    /// The accessors a subscript may have.
    static let subscriptAccessors = ["get", "set", "_modify"]
    /// The accessors a computed property has.
    static let propertyAccessors = ["get", "set"]
    /// How many members are drawn.
    static let memberCount = 1...3
    /// How many parameters a member has, its tag aside.
    static let parameterCount = 0...4
    /// How many pieces a body has.
    static let pieceCount = 0...24
    /// How many bodies a member draws: a subscript's three accessors' need
    /// the most, and the other forms leave some unused.
    static let bodyCount = subscriptAccessors.count
    /// How often accessors stand on one line.
    static let oneLineRate: Float = 0.5
    /// How often `Host` has a scored initial value, and how often a macro's
    /// arguments hold a function.
    static let extraRate: Float = 0.2

    /// What a draw counts for a subscript with explicit accessors.
    static let accessorSubscript = "a subscript through its accessors"
    /// What it counts for one with a parameter that adds to a count.
    static let placedKind = "a subscript through its accessors with a parameter kind"
    /// What it counts for two accessors of one declaration on one line.
    static let oneLineAccessors = "accessors on one line"
    /// What it counts for a computed property.
    static let propertyAccessor = "a property's accessors"
    /// What it counts for a function on line 1 after a byte order mark.
    static let markedFunction = "a function on line 1 after a byte order mark"
    /// What it counts for one on line 1 with no mark before it.
    static let unmarkedFunction = "a function on line 1 with no byte order mark"
    /// What it counts for a nested function.
    static let nestedFunction = "a nested function"
    /// What it counts for a subscript whose body is its getter's.
    static let shorthandSubscript = "a shorthand subscript"
    /// What it counts for a `func` with a call in a closure that has a key.
    static let closureFunction = "calls in a closure"
    /// What it counts for a scored initial value.
    static let initialValue = "a scored initial value"
    /// What it counts for a function in a macro's arguments.
    static let macroArgument = "a function in a macro's arguments"
    /// What it counts for a call key that one body calls twice.
    static let repeatedKey = "a key called twice"
    /// What it counts for two headline keys of one body with one base name.
    static let sharedBaseName = "a base name of two keys"
    /// What it counts for a call that is no key.
    static let keylessCall = "a call that is no key"

    /// A body: pieces in the order drawn.
    static let body = Pick.element(of: pieces).array(of: pieceCount)

    /// A member: the accessors are ordered by keys, and a subscript has as
    /// many as `accessorCount` says.
    static let member = zip(
        Pick.element(of: forms),
        Pick.element(of: parameterTexts).array(of: parameterCount),
        RawCouplingGen.keys(subscriptAccessors.count),
        Gen<Int>.value(in: 1...subscriptAccessors.count),
        Gen.bool(oneLineRate),
        body.array(of: bodyCount)
    )
    .map { form, parameters, keys, accessorCount, isOnOneLine, bodies in
        let order = RawCouplingGen.order(keys)
        let accessors = switch form {
        case .accessorSubscript:
            Array(order.map { subscriptAccessors[$0] }.prefix(accessorCount))

        case .property:
            order.filter(propertyAccessors.indices.contains).map { propertyAccessors[$0] }

        default:
            [String]()
        }
        let used = form == .nestingFunction ? memberCount.lowerBound + 1 : max(accessors.count, 1)
        return FunctionBodyDraft.Member(
            form: form,
            parameters: parameters,
            accessors: accessors,
            isOnOneLine: isOnOneLine,
            bodies: Array(bodies.prefix(used))
        )
    }

    /// A drafted file.
    static let drafted = zip(
        Pick.element(of: openings),
        member.array(of: memberCount),
        Gen.bool(extraRate),
        Gen.bool(extraRate),
        Gen<Int>.value(in: scaffold.indices)
    )
    .map { opening, members, hasInitialValue, hasMacroFunction, decoy in
        FunctionBodyDraft(
            opening: opening,
            members: members,
            hasInitialValue: hasInitialValue,
            hasMacroFunction: hasMacroFunction,
            decoy: decoy
        )
    }

    /// The call keys of `body`, one for each call that has one, repeats
    /// kept.
    private static func keys(of body: [FunctionBodyDraft.Piece]) -> [FunctionBodyModel.CallKey] {
        body.flatMap(\.statements).compactMap { statement in
            if case .call(let call) = statement {
                return FunctionBodyModel.key(of: call)
            }
            return nil
        }
    }

    /// The classes `draft` falls in, by its decisions alone.
    static func labels(of draft: FunctionBodyDraft) -> [String] {
        let drawnForms = Set(draft.members.map(\.form))
        let subscripts = draft.members.filter { $0.form == .accessorSubscript }
        let bodies = draft.members.flatMap(\.bodies)
        let inClosures = draft.members.filter { $0.form == .closureFunction }.flatMap(\.bodies)
        let keyless = Set(keylessCalls.map(\.text))
        let sharesBaseName = bodies.contains { body in
            let headline = Set(keys(of: body)).filter { FunctionBodyModel.apartKinds.contains($0.kind) == false }
            return Set(headline.map(\.baseName)).count < headline.count
        }
        let reached = [
            (accessorSubscript, subscripts.isEmpty == false),
            (placedKind, subscripts.contains { $0.parameters.contains { $0.text != parameterTexts[0].text } }),
            (oneLineAccessors, draft.members.contains { $0.isOnOneLine && $0.accessors.count > 1 }),
            (propertyAccessor, drawnForms.contains(.property)),
            (markedFunction, draft.opening == .markedFunction),
            (unmarkedFunction, draft.opening == .plainFunction),
            (nestedFunction, drawnForms.contains(.nestingFunction)),
            (shorthandSubscript, drawnForms.contains(.shorthandSubscript)),
            (closureFunction, inClosures.contains { keys(of: $0).isEmpty == false }),
            (initialValue, draft.hasInitialValue),
            (macroArgument, draft.hasMacroFunction),
            (repeatedKey, bodies.contains { Set(keys(of: $0)).count < keys(of: $0).count }),
            (sharedBaseName, sharesBaseName),
            (keylessCall, bodies.contains { $0.contains { keyless.contains($0.text) } })
        ]
        return reached.filter(\.1).map(\.0)
    }
}
