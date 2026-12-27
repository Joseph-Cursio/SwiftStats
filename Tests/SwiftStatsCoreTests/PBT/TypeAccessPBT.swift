import PropertyBased
@testable import SwiftStatsCore
import Testing

/// Properties of the type access index's reading of an extended type
/// (PRD §6.1, the access caps of `TypeAccessIndex`): a type path an
/// extension names reads without its generic arguments, however they nest
/// and whatever closures they hold, since the `>` of a `->` closes no
/// bracket (decided 2026-12-01). The fixed examples are in
/// `FunctionAccessTests`; the property has its own, calling its shared
/// check, and a meta-test feeding planted defects' output to that check.
/// It parses nothing.
@Suite("Type access: properties", .tags(.pbt))
struct TypeAccessPBT {
    /// The property's base runs, over the engine's 100: a draw and a read
    /// cost microseconds. The rarest class, a nested generic, came in 408
    /// of `TypeAccessGenTests`' 1,000 draws; design D14: `(1 - 0.408)^200`,
    /// about 10^-45, is the chance a run misses it.
    static let unspecializedRuns = 200
    /// What the tally counts for a path with generic arguments.
    static let generic = "a generic"
    /// What it counts for a `->` inside an argument.
    static let arrowInside = "a -> inside an argument"
    /// What it counts for a generic nested in an argument.
    static let nestedGeneric = "a nested generic"
    /// What it counts for a generic on a component that isn't the last.
    static let genericBeforeLast = "a generic on a component that is not last"
    /// The classes the property must reach.
    static let antecedents = [generic, arrowInside, nestedGeneric, genericBeforeLast]

    /// Records an issue naming `subject`, in ASCII, for each law in `laws`
    /// that fails; whether all hold.
    static func holds(_ laws: [(holds: Bool, law: String)], subject: String) -> Bool {
        for law in laws where law.holds == false {
            Issue.record(Comment(rawValue: PBTTrace.ascii("\(subject) fails: it \(law.law)")))
        }
        return laws.allSatisfy(\.holds)
    }

    /// The classes `draft` falls in.
    static func labels(of draft: GenericPathDraft) -> [String] {
        let arguments = draft.arguments
        return [
            (arguments.isEmpty == false, generic),
            (arguments.contains(where: \.hasArrow), arrowInside),
            (arguments.contains(where: \.hasNestedGeneric), nestedGeneric),
            (draft.components.dropLast().contains { $0.arguments.isEmpty == false }, genericBeforeLast)
        ]
        .filter(\.0)
        .map(\.1)
    }

    /// Whether `read`, `TypeAccessIndex.unspecialized` of `draft`'s
    /// rendered path, is the path's names joined by `.`. Records an issue
    /// when it isn't.
    static func checkUnspecialized(_ draft: GenericPathDraft, read: String) -> Bool {
        holds(
            [(read == draft.expected, "gives \(read.debugDescription), not \(draft.expected.debugDescription)")],
            subject: "reading \(draft.testDescription)"
        )
    }

    /// `path` without generic arguments as read before the decision of
    /// 2026-12-01, every `>` closing a bracket, as a planted defect reads it.
    static func unspecializedBeforeDecision(_ path: String) -> String {
        var depth = 0
        var result = ""
        for character in path {
            if character == "<" {
                depth += 1
            } else if character == ">" {
                depth -= 1
            } else if depth == 0 {
                result.append(character)
            }
        }
        return result
    }

    /// The draft of `components`, written with spaces.
    static func path(_ components: [GenericPathDraft.Component]) -> GenericPathDraft {
        GenericPathDraft(components: components, spaced: true)
    }

    // MARK: unspecialized

    /// Invariant: a type path with generic arguments reads as its
    /// components' names joined by `.`, whatever the arguments hold.
    /// Why it holds: `TypeAccessIndex.unspecialized`'s doc comment
    /// (`Outer<T>.Inner<U>` reads `Outer.Inner`, `Box<() -> Void>` reads
    /// `Box`, decided 2026-12-01), which `memberCap(ofExtendedBy:in:)` and
    /// the typed-extension caps rely on.
    /// Why it might not: the grammar is closed (an identifier, `[A]`,
    /// `A?`, `(A, B)`, `() -> A`, `(A) throws -> B`, `Box<...>`), nested
    /// at most two deep with at most three arguments a list (assumed: an
    /// extension names a short path); a `>` in a comparison or an operator
    /// name can't stand in a type.
    /// Oracle: the generating model; planted defects: every `>` closing a
    /// bracket (the rule before the decision) and the arguments kept, each
    /// detected.
    /// Tier: Strict (stop-ship).
    @Test(
        "a type path reads without its generic arguments, however they nest and whatever closures they hold",
        .timeLimit(PBTBudget.timeLimit)
    )
    func unspecializedDropsEveryGenericArgument() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.unspecializedRuns), input: GenericPathGen.paths) { draft in
            PBTTrace.note(draft)
            Self.labels(of: draft).forEach(tally.fire)
            let read = TypeAccessIndex.unspecialized(draft.rendered)
            if Self.checkUnspecialized(draft, read: read) == false {
                PBTTrace.firstFailure(draft, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.antecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }

    @Test("Box<() -> Void> reads Box, unspaced too")
    func closureArgumentReads() {
        let box = GenericPathDraft.Component(name: "Box", arguments: [.thunk(.name("Void"))])

        for draft in [Self.path([box]), GenericPathDraft(components: [box], spaced: false)] {
            #expect(Self.checkUnspecialized(draft, read: TypeAccessIndex.unspecialized(draft.rendered)))
        }
        #expect(Self.path([box]).rendered == "Box<() -> Void>")
    }

    @Test("Outer<T>.Inner<U> reads Outer.Inner")
    func genericBeforeLastReads() {
        let draft = Self.path([
            GenericPathDraft.Component(name: "Outer", arguments: [.name("T")]),
            GenericPathDraft.Component(name: "Inner", arguments: [.name("U")])
        ])

        #expect(Self.checkUnspecialized(draft, read: TypeAccessIndex.unspecialized(draft.rendered)))
    }

    @Test("Dictionary<String, (Int) throws -> Bool> reads Dictionary")
    func functionValueReads() {
        let draft = Self.path([
            GenericPathDraft.Component(name: "Dictionary", arguments: [
                .name("String"), .throwing(.name("Int"), .name("Bool"))
            ])
        ])

        #expect(Self.checkUnspecialized(draft, read: TypeAccessIndex.unspecialized(draft.rendered)))
        #expect(draft.rendered == "Dictionary<String, (Int) throws -> Bool>")
    }

    @Test("planted defects' readings fail the unspecialised path's law")
    func unspecializedDefectsDetected() {
        let draft = Self.path([
            GenericPathDraft.Component(name: "Outer", arguments: [.box([.thunk(.name("Void"))])]),
            GenericPathDraft.Component(name: "Inner", arguments: [])
        ])

        #expect(Self.checkUnspecialized(draft, read: TypeAccessIndex.unspecialized(draft.rendered)))
        PlantedDefect.expectDetected("every > closing a bracket", sourceLocation: #_sourceLocation) {
            Self.checkUnspecialized(draft, read: Self.unspecializedBeforeDecision(draft.rendered))
        }
        PlantedDefect.expectDetected("the arguments kept", sourceLocation: #_sourceLocation) {
            Self.checkUnspecialized(draft, read: draft.rendered)
        }
    }
}
