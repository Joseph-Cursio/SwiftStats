//
//  FunctionIdentityPBT+KeyModel.swift
//  SwiftStatsCoreTests
//
//  The key model property: the raw keys `FunctionCollector` builds for
//  drafted snippets (`KeyModelGen`) are the keys the draft gives (PRD
//  §6.1): the type's path, an extension's `where` clause, the
//  declaration with its own `where` clause, neither ending in a comma
//  (decided 2026-12-01), the file when the extension is `private` or
//  `fileprivate` or the type file-scoped (a local type of its name in a
//  private extension doesn't make it so), a subscript's labels, and the
//  variable whose attribute's argument declares a function. The
//  invariance properties (P4.1, P4.4) compare a file with itself edited,
//  so they can't see a rule broken alike on both sides. Its check, its
//  classes, the property, its examples (a trailing comma on every kind of
//  clause in a private extension of a nested type, two-name subscript
//  parameters in a private type, an unmodified extension of an internal
//  type, and one beside local types of its name), and a meta-test feeding planted defects' output to the check.
//  It parses snippets.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// The key model property: keys follow the declaration model.
extension FunctionIdentityPBT {
    /// The key model property's base runs, over the engine's 100: a draw
    /// parses and collects one snippet of a few lines, about a
    /// millisecond. The rarest class, an extension with no file scope of
    /// an internal `Outer.T` beside local types of its name, came in 61 of
    /// `KeyModelGenTests`' 1,000 draws; design D14: `(1 - 0.061)^250`,
    /// about 1.5 * 10^-7, is the chance a run misses it.
    static let keyModelRuns = 250
    /// What the tally counts for a `private` or `fileprivate` extension.
    static let privateExtension = "a private or fileprivate extension"
    /// What it counts for a `private` type.
    static let privateType = "a private type"
    /// What it counts for an extension with no file scope of an internal type.
    static let plainExtension = "an extension of an internal type, not file-scoped"
    /// What it counts for a subscript parameter written with two names.
    static let twoNameSubscript = "a subscript parameter with two names"
    /// What it counts for an extension of the nested type.
    static let nestedExtension = "an extension of Outer.T"
    /// What it counts for an extension, with no file scope, of an internal
    /// nested type whose name local types of private extensions share.
    static let localNamesake = "an internal Outer.T extended, beside a local T in a private extension"
    /// The kinds a `where` clause may go on: the three members', then an
    /// extension's.
    static let clauseKinds: [KeyModelDraft.Kind?] = [.function, .initializer, .subscriptDeclaration, nil]
    /// The classes the property must reach.
    static let keyModelAntecedents = clauseKinds.map(whereLabel) + clauseKinds.map(commaLabel)
        + [privateExtension, privateType, plainExtension, twoNameSubscript, nestedExtension, localNamesake]

    /// The tally's label for a `where` clause on a member of `kind`, or on
    /// an extension (nil).
    static func whereLabel(_ kind: KeyModelDraft.Kind?) -> String {
        "a where clause on \(kindName(kind))"
    }

    /// The tally's label for a trailing comma ending such a clause.
    static func commaLabel(_ kind: KeyModelDraft.Kind?) -> String {
        "a trailing comma ending the where clause of \(kindName(kind))"
    }

    /// What `kind` is called in a label; an extension for nil.
    static func kindName(_ kind: KeyModelDraft.Kind?) -> String {
        switch kind {
        case .function:
            return "a function"

        case .initializer:
            return "an initialiser"

        case .subscriptDeclaration:
            return "a subscript"

        case nil:
            return "an extension"
        }
    }

    /// The classes `draft` falls in.
    static func keyModelLabels(of draft: KeyModelDraft) -> [String] {
        typealias Clause = (kind: KeyModelDraft.Kind?, clause: KeyModelDraft.WhereClause)
        var clauses: [Clause] = draft.members.compactMap { member in
            member.whereClause.map { (member.kind, $0) }
        }
        if draft.isExtension, let clause = draft.extensionWhere {
            clauses.append((nil, clause))
        }
        let commas = clauses.filter(\.clause.trailingComma)
        let labels = clauses.map { whereLabel($0.kind) } + commas.map { commaLabel($0.kind) }
        let twoNames = draft.members.contains { member in
            member.kind == .subscriptDeclaration && member.parameters.contains { $0.names == 1 }
        }
        return Set(labels + [
            (draft.isExtension && ["private", "fileprivate"].contains(draft.modifier), privateExtension),
            (draft.isPrivateType, privateType),
            (draft.isExtension && draft.isFileScoped == false, plainExtension),
            (twoNames, twoNameSubscript),
            (draft.isExtension && draft.isNested, nestedExtension),
            (draft.isExtension && draft.isNested && draft.isFileScoped == false, localNamesake)
        ]
        .filter(\.0)
        .map(\.1))
        .sorted()
    }

    /// Whether `keys`, the raw keys `FunctionCollector` builds for
    /// `draft`'s snippet, are the draft's, in source order. Records an
    /// issue when they aren't.
    static func checkKeyModel(_ draft: KeyModelDraft, keys: [String]) -> Bool {
        let expected = draft.expected
        return holds(
            [(keys == expected, "gives the keys \(keys), not \(expected)")],
            subject: "collecting \(draft.testDescription)"
        )
    }

    /// The raw keys `FunctionCollector` builds for `draft`'s snippet,
    /// decoded as a scan decodes it; empty when it doesn't decode.
    static func modelKeys(of draft: KeyModelDraft) -> [String] {
        guard let file = ParsedFileHarness.decoded(Data(draft.source.utf8)) else {
            return []
        }
        return FunctionCollector.collect(file.tree, context: Self.context(of: file)).map(\.key)
    }

    /// A member of `kind` with `parameters`, the plainest return, not
    /// failable, and `clause`.
    static func modelMember(
        _ kind: KeyModelDraft.Kind,
        _ parameters: [KeyModelDraft.Parameter],
        _ clause: KeyModelDraft.WhereClause?
    ) -> KeyModelDraft.Member {
        KeyModelDraft.Member(kind: kind, parameters: parameters, returnType: 1, isFailable: false, whereClause: clause)
    }

    // MARK: Key model

    /// Invariant: the raw key of each function, initialiser and subscript
    /// in a type's body or in an extension of it is the module, the type's
    /// path with an extension's `where` clause, and the declaration with
    /// its own, no clause ending in a comma; then the file when the
    /// extension is `private` or `fileprivate` or the type file-scoped;
    /// a subscript parameter's label is `_` unless written with two names.
    /// A function of a type local to an attribute's argument is keyed under
    /// the attribute's variable.
    /// Why it holds: PRD §6.1 (keys); `CanonicalText`'s header and
    /// `render(whereClause:)` (decided 2026-12-01: a comma ending a
    /// `where` clause is left out); `DeclarationRenderer`'s doc comments;
    /// `FileScopedTypes`' header (an extension of a file-scoped type needs
    /// the file) and doc comments (a type in a getter or closure is local).
    /// Why it might not: the grammar is closed: one type, at the top or in
    /// `enum Outer`, at most three members of two parameters, clauses from
    /// three requirements (assumed: enough to reach every rule here); a
    /// clause on a non-generic member or a `public` extension of an
    /// internal type is code the compiler may reject, and SwiftStats keys
    /// it all the same.
    /// Oracle: the generating model; planted defects: the trailing comma
    /// kept (the rule before the decision), a private extension's members
    /// missing the file, subscript labels taken from the first name, a
    /// local type's namesake given the file (the rule before 2026-12-18),
    /// and a function in an attribute's argument keyed as a member (the
    /// rule before 2026-12-19), each detected.
    /// Tier: Strict (stop-ship).
    @Test(
        "a member's raw key is its path, its clauses without a trailing comma, its declaration and its file scope",
        .timeLimit(PBTBudget.timeLimit)
    )
    func keysFollowTheDeclarationModel() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.keyModelRuns), input: KeyModelGen.snippets) { draft in
            PBTTrace.note(draft)
            Self.keyModelLabels(of: draft).forEach(tally.fire)
            guard let file = ParsedFileHarness.decoded(Data(draft.source.utf8)) else {
                Issue.record("a drafted snippet didn't decode as UTF-8: \(draft.testDescription)")
                return
            }
            let keys = FunctionCollector.collect(file.tree, context: Self.context(of: file)).map(\.key)
            if Self.checkKeyModel(draft, keys: keys) == false {
                PBTTrace.firstFailure(draft, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.keyModelAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }

    @Test("a trailing comma ends every kind of where clause in a private extension of Outer.T, and no key keeps it")
    func trailingCommasDropped() {
        let comma = KeyModelDraft.WhereClause(requirements: [0, 2], trailingComma: true)
        let one = [KeyModelDraft.Parameter(names: 0, type: 0)]
        let draft = KeyModelDraft(
            isNested: true,
            isPrivateType: false,
            isExtension: true,
            modifier: "private",
            extensionWhere: comma,
            members: [
                Self.modelMember(.function, one, comma),
                Self.modelMember(.initializer, one, comma),
                Self.modelMember(.subscriptDeclaration, one, comma)
            ],
            trivia: [" "]
        )

        #expect(Self.checkKeyModel(draft, keys: Self.modelKeys(of: draft)))
        #expect(draft.expected[0]
            == "Lib::Outer.T where U: Equatable, Element: Sendable::func f0(a: Int) -> Int where U: Equatable, "
            + "Element: Sendable @ Sources/Lib/File.swift")
    }

    @Test("a subscript parameter is labelled only when written with two names, in a private type's body")
    func subscriptLabels() {
        let draft = KeyModelDraft(
            isNested: false,
            isPrivateType: true,
            isExtension: false,
            modifier: "",
            extensionWhere: nil,
            members: [
                Self.modelMember(
                    .subscriptDeclaration,
                    [KeyModelDraft.Parameter(names: 1, type: 0), KeyModelDraft.Parameter(names: 0, type: 2)],
                    nil
                )
            ],
            trivia: ["\n", " /* c */ "]
        )

        #expect(Self.checkKeyModel(draft, keys: Self.modelKeys(of: draft)))
        #expect(draft.expected == ["Lib::T::subscript(a: Int, _: String) -> Int @ Sources/Lib/File.swift"])
    }

    @Test("an unmodified extension of an internal type keys its failable initialiser with no file")
    func plainExtensionUnscoped() {
        let draft = KeyModelDraft(
            isNested: false,
            isPrivateType: false,
            isExtension: true,
            modifier: "",
            extensionWhere: nil,
            members: [
                KeyModelDraft.Member(
                    kind: .initializer,
                    parameters: [KeyModelDraft.Parameter(names: 2, type: 1)],
                    returnType: 0,
                    isFailable: true,
                    whereClause: nil
                )
            ],
            trivia: [" "]
        )

        #expect(Self.checkKeyModel(draft, keys: Self.modelKeys(of: draft)))
        #expect(draft.expected == ["Lib::T::init?(_: [U])"])
    }

    @Test("an extension of an internal Outer.T keys its function with no file, beside local types named T")
    func localNamesakesUnscoped() {
        let draft = KeyModelDraft(
            isNested: true,
            isPrivateType: false,
            isExtension: true,
            modifier: "",
            extensionWhere: nil,
            members: [Self.modelMember(.function, [], nil)],
            trivia: [" "]
        )
        let keys = Self.modelKeys(of: draft)

        #expect(Self.checkKeyModel(draft, keys: keys))
        #expect(draft.expected == [
            "Lib::Outer.T::func f0() -> Int",
            "Lib::Outer::var made: Int { get } @ Sources/Lib/File.swift",
            "Lib::Outer::static var worn: Int <attributes> @ Sources/Lib/File.swift / T::func fit()"
        ])
        PlantedDefect.expectDetected("a local type's namesake given the file", sourceLocation: #_sourceLocation) {
            Self.checkKeyModel(draft, keys: [keys[0] + " @ " + KeyModelDraft.file] + keys.dropFirst())
        }
        let asMember = "a function in an attribute's argument keyed as a member"
        PlantedDefect.expectDetected(asMember, sourceLocation: #_sourceLocation) {
            let member = "Lib::Outer.T::func fit() @ " + KeyModelDraft.file
            return Self.checkKeyModel(draft, keys: keys.dropLast() + [member])
        }
    }

    @Test("planted defects' keys fail the key model property's law")
    func keyModelDefectsDetected() {
        let comma = KeyModelDraft.WhereClause(requirements: [1], trailingComma: true)
        let draft = KeyModelDraft(
            isNested: false,
            isPrivateType: false,
            isExtension: true,
            modifier: "fileprivate",
            extensionWhere: nil,
            members: [
                Self.modelMember(.function, [], comma),
                Self.modelMember(.subscriptDeclaration, [KeyModelDraft.Parameter(names: 0, type: 0)], nil)
            ],
            trivia: [" "]
        )
        let keys = Self.modelKeys(of: draft)
        let filePart = " @ " + KeyModelDraft.file

        #expect(Self.checkKeyModel(draft, keys: keys))
        PlantedDefect.expectDetected("the trailing comma kept", sourceLocation: #_sourceLocation) {
            Self.checkKeyModel(draft, keys: keys.map { $0.replacingOccurrences(of: "U == Int", with: "U == Int,") })
        }
        let missingFile = "a private extension's members missing the file"
        PlantedDefect.expectDetected(missingFile, sourceLocation: #_sourceLocation) {
            Self.checkKeyModel(draft, keys: keys.map { $0.replacingOccurrences(of: filePart, with: "") })
        }
        PlantedDefect.expectDetected("subscript labels from the first name", sourceLocation: #_sourceLocation) {
            let relabelled = keys.map { $0.replacingOccurrences(of: "subscript(_:", with: "subscript(a:") }
            return Self.checkKeyModel(draft, keys: relabelled)
        }
    }
}
