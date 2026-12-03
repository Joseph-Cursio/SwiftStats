//
//  FunctionIdentityPBT+TestClasses.swift
//  SwiftStatsCoreTests
//
//  The test case class property: `TestCaseClassIndex` on drafted test
//  targets (`TestClassGen`), whose classes share simple names, chain
//  through intermediate bases across files, and form cycles: the names
//  found are exactly those some declared superclass chain takes to
//  `XCTestCase`, in the files' order and its reverse (decision U23).
//  P4.10 checks only that collecting in any order keeps the records, so
//  it can't see a rule broken the same way in every order. Its check,
//  its classes, the property, its examples (a name shared across enums
//  with different superclasses, a chain through a base in another file, a
//  cycle), and a meta-test feeding planted defects' output to the check.
//  It parses snippets.
//

import PropertyBased
import SwiftParser
@testable import SwiftStatsCore
import Testing

/// The test case class property: the names that reach `XCTestCase`.
extension FunctionIdentityPBT {
    /// The test case class property's base runs, over the engine's 100: a
    /// draw parses at most three one-line-a-class files, under a
    /// millisecond. The rarest class, a chain through an intermediate base,
    /// came in 269 of `TestClassGenTests`' 1,000 draws; design D14:
    /// `(1 - 0.269)^200`, about 6 * 10^-28, is the chance a run misses it.
    static let testClassRuns = 200
    /// What the tally counts for a test case class found.
    static let testCaseClass = "a test case class"
    /// What it counts for a declared name that isn't one.
    static let otherClass = "a class that is not one"
    /// What it counts for a name declared with different superclasses.
    static let sharedName = "a name shared with different superclasses"
    /// What it counts for a test case class reached only through a base.
    static let throughBase = "a chain through an intermediate base"
    /// What it counts for a cycle of superclasses.
    static let superclassCycle = "a cycle"
    /// What it counts for `XCTest.XCTestCase` written qualified.
    static let qualifiedRoot = "a qualified XCTest.XCTestCase"
    /// The classes the property must reach.
    static let testClassAntecedents = [
        testCaseClass, otherClass, sharedName, throughBase, superclassCycle, qualifiedRoot
    ]

    /// The classes `draft` falls in.
    static func testClassLabels(of draft: TestClassDraft) -> [String] {
        let graph = draft.graph
        let expected = draft.expected
        let cyclic = graph.keys.contains { name in
            draft.closure(of: name, in: graph).contains(name)
        }
        return [
            (expected.isEmpty == false, testCaseClass),
            (graph.keys.contains { expected.contains($0) == false }, otherClass),
            (graph.values.contains { $0.count > 1 }, sharedName),
            (expected.contains { graph[$0]?.contains(TestClassDraft.root) == false }, throughBase),
            (cyclic, superclassCycle),
            (draft.files.joined().contains { $0.superclass == "XCTest.XCTestCase" }, qualifiedRoot)
        ]
        .filter(\.0)
        .map(\.1)
    }

    /// Whether `found` and `foundReversed`, `TestCaseClassIndex
    /// .testCaseClasses` of `draft`'s files in order and in reverse, are
    /// the draft's test case classes. Records an issue for each that fails.
    static func checkTestClasses(_ draft: TestClassDraft, found: Set<String>, foundReversed: Set<String>) -> Bool {
        let expected = draft.expected
        return holds(
            [
                (found == expected, "finds \(found.sorted()), not \(expected.sorted())"),
                (
                    foundReversed == expected,
                    "finds \(foundReversed.sorted()) in reverse order, not \(expected.sorted())"
                )
            ],
            subject: "indexing \(draft.testDescription)"
        )
    }

    /// Whether `TestCaseClassIndex` finds `draft`'s test case classes in
    /// either order, through `checkTestClasses`.
    static func checkTestClasses(_ draft: TestClassDraft) -> Bool {
        let trees = draft.sources.map { Parser.parse(source: $0) }
        return checkTestClasses(
            draft,
            found: TestCaseClassIndex.testCaseClasses(in: trees),
            foundReversed: TestCaseClassIndex.testCaseClasses(in: trees.reversed())
        )
    }

    /// A class declaration of the draft.
    static func testClass(_ name: String, in enclosing: String?, _ superclass: String?) -> TestClassDraft.Declaration {
        TestClassDraft.Declaration(name: name, enclosing: enclosing, superclass: superclass)
    }

    // MARK: Test case classes

    /// Invariant: the test case classes of a target's files are exactly
    /// the simple names some chain of declared superclasses takes to
    /// `XCTestCase`, whatever order the files come in.
    /// Why it holds: `TestCaseClassIndex`'s header and doc comments (a name
    /// counts when any class declared with it reaches `XCTestCase`, decided
    /// 2026-12-01, U23; every superclass declared for a name is followed;
    /// a cycle ends the walk).
    /// Why it might not: classes are known by simple name, so a qualified
    /// superclass reads as its last component; at most three files of four
    /// classes each, from four names (assumed: enough for shared names,
    /// chains and cycles); only a class's first inherited type counts, and
    /// none here has a second.
    /// Oracle: the generating model (a fixed point of the superclass
    /// graph); planted defects: the first declaration of a name winning
    /// (order-dependent, before U23), no transitive superclasses, and
    /// every class with a superclass counted, each detected.
    /// Tier: Strict (stop-ship).
    @Test(
        "a target's test case classes are the names a chain of superclasses takes to XCTestCase, in any file order",
        .timeLimit(PBTBudget.timeLimit)
    )
    func testCaseClassesAreTheReachableNames() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.testClassRuns), input: TestClassGen.targets) { draft in
            PBTTrace.note(draft)
            Self.testClassLabels(of: draft).forEach(tally.fire)
            let trees = draft.sources.map { Parser.parse(source: $0) }
            let found = TestCaseClassIndex.testCaseClasses(in: trees)
            let foundReversed = TestCaseClassIndex.testCaseClasses(in: trees.reversed())
            if Self.checkTestClasses(draft, found: found, foundReversed: foundReversed) == false {
                PBTTrace.firstFailure(draft, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.testClassAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }

    @Test("a name declared in two enums, one an XCTestCase and one an NSObject, is a test case class")
    func sharedNameCounts() {
        let draft = TestClassDraft(files: [
            [Self.testClass("Probe", in: "Beta", "NSObject")],
            [Self.testClass("Probe", in: "Alpha", "XCTestCase")]
        ])

        #expect(Self.checkTestClasses(draft))
        #expect(draft.expected == ["Probe"])
    }

    @Test("a chain through a base declared in another file reaches XCTest.XCTestCase")
    func chainAcrossFiles() {
        let draft = TestClassDraft(files: [
            [Self.testClass("Deep", in: nil, "Base")],
            [Self.testClass("Base", in: nil, "XCTest.XCTestCase"), Self.testClass("Case", in: nil, nil)]
        ])

        #expect(Self.checkTestClasses(draft))
        #expect(draft.expected == ["Base", "Deep"])
    }

    @Test("a cycle of superclasses ends, and a name in it with another way to XCTestCase still counts")
    func cycleEnds() {
        let file = [
            Self.testClass("Probe", in: nil, "Base"), Self.testClass("Base", in: nil, "Probe"),
            Self.testClass("Deep", in: nil, "Case"), Self.testClass("Case", in: "Alpha", "Deep"),
            Self.testClass("Case", in: "Beta", "XCTestCase")
        ]
        let draft = TestClassDraft(files: [file])

        #expect(Self.checkTestClasses(draft))
        #expect(draft.expected == ["Case", "Deep"])
    }

    @Test("planted defects' readings fail the test case class property's law")
    func testClassDefectsDetected() {
        let draft = TestClassDraft(files: [
            [Self.testClass("Probe", in: "Beta", "NSObject"), Self.testClass("Deep", in: nil, "Base")],
            [
                Self.testClass("Probe", in: "Alpha", "XCTestCase"), Self.testClass("Base", in: nil, "XCTestCase"),
                Self.testClass("Case", in: nil, "NSObject")
            ]
        ])

        #expect(Self.checkTestClasses(draft))
        PlantedDefect.expectDetected("the first declaration of a name winning", sourceLocation: #_sourceLocation) {
            Self.checkTestClasses(draft, found: ["Base", "Deep"], foundReversed: ["Base", "Deep", "Probe"])
        }
        PlantedDefect.expectDetected("no transitive superclasses", sourceLocation: #_sourceLocation) {
            Self.checkTestClasses(draft, found: ["Base", "Probe"], foundReversed: ["Base", "Probe"])
        }
        PlantedDefect.expectDetected("every class with a superclass counted", sourceLocation: #_sourceLocation) {
            Self.checkTestClasses(draft, found: Set(draft.graph.keys), foundReversed: Set(draft.graph.keys))
        }
    }
}
