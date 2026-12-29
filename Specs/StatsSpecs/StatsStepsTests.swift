import Foundation
import Gherkin
import GherkinTesting
import Testing

/// The step definitions themselves. Each failing scenario here says something
/// false, so the step that checks it must fail: if it passed, a feature that
/// said the same would pass too, and the documentation would be wrong
/// unnoticed. The features themselves show that each step can pass. The
/// scenarios are in an extension per area.
@Suite("Specs: the steps")
struct StatsStepsTests {
    /// A scenario whose step must fail.
    struct FailingCase: Sendable, CustomTestStringConvertible {
        /// What is wrong with it.
        let testDescription: String
        /// Its steps, as under `Scenario:`.
        let steps: String
        /// The start of the step that must stop it.
        let failingStep: String
        /// Words the failure must hold.
        let message: String

        /// A case. Fields are documented on their properties.
        init(_ testDescription: String, _ steps: String, failsAt failingStep: String, saying message: String) {
            self.testDescription = testDescription
            self.steps = steps
            self.failingStep = failingStep
            self.message = message
        }
    }

    /// Every failing scenario.
    static let failing = failingForKeys + failingForCommits + failingForHistory + failingForConfiguration
        + failingForDiagnostics + failingForBuildDirectory + failingForCounts
        + failingForLinkedTests + failingForStartedPrograms + failingForFailedTests
        + failingForPropertyTests + failingForClones + failingForMutation
        + failingForMutationResume + failingForMutationCopy
        + failingForRiskMarkers + failingForTestOnly + failingForDeadButTested
        + failingForUnusedCode + failingForCoupling
        + failingForWorkingTree + failingForKilledScan + failingForLeftOut + failingForSwiftLint
        + failingForPackageStory + failingForTerminal

    /// Every phrase the step definitions match.
    private static func phrases() throws -> [String] {
        try StatsSteps.registry().definitions.map(\.expression.source)
    }

    /// Runs `steps` as one scenario.
    static func run(_ steps: String) async throws -> ScenarioResult {
        let source = "Feature: F\n  Scenario: S\n" + steps
        let pickle = try #require(PickleCompiler.compile(GherkinParser.parse(source, uri: "steps.feature")).first)
        return await ScenarioRunner(registry: try StatsSteps.registry()) { StatsWorld() }.run(pickle)
    }

    @Test("a step that checks something false fails, and says what is true", arguments: failing)
    func theStepFails(_ example: FailingCase) async throws {
        let result = try await Self.run(example.steps)
        let failure = try #require(result.failure, "It passed: \(result.steps.map(\.step.text))")
        guard case .failed(let message) = failure.status else {
            Issue.record("Expected the step to fail, but it is \(failure.status).")
            return
        }

        #expect(failure.step.text.hasPrefix(example.failingStep))
        #expect(message.contains(example.message), "\(message)")
    }

    @Test("Specs/STEPS.md lists every phrase, and no other")
    func stepsAreListed() throws {
        let page = FeatureFiles.shared.directory.deletingLastPathComponent().appendingPathComponent("STEPS.md")
        let listed = try String(contentsOf: page, encoding: .utf8)
            .split(separator: "\n")
            .compactMap { $0.firstMatch(of: /^\| `(?:Given|When|Then) ([^`]+)`/) }
            .map { String($0.1) }

        #expect(listed.sorted() == (try Self.phrases()).sorted())
    }

    @Test("every scenario checks something")
    func everyScenarioChecks() {
        let unchecked = FeatureFiles.shared.scenarios.map(\.pickle).filter { pickle in
            pickle.steps.contains { $0.type == .outcome } == false
        }

        #expect(unchecked.map(\.name).isEmpty)
    }

    @Test("a feature uses every phrase")
    func everyPhraseIsUsed() throws {
        let steps = Set(FeatureFiles.shared.scenarios.flatMap(\.pickle.steps).map(\.text))
        let unused = try Self.phrases().filter { phrase in
            let expression = try CucumberExpression(phrase)
            return steps.contains { expression.match($0) != nil } == false
        }

        #expect(unused.isEmpty)
    }
}
