//
//  PropertyRun.swift
//  SwiftStatsCoreTests
//
//  What one property check has done so far: how many inputs held, which
//  failed last, the work it took, and what to say when a limit stopped it.
//

import Foundation
import PropertyBased
import Testing

/// One check's progress, for `propertyCheck(count:input:limits:perform:)`.
struct PropertyRun<Value> {
    /// What running a property's body on one input showed.
    struct Outcome {
        /// Whether the body recorded an issue or threw an error.
        let hasFailed: Bool
        /// The error the body threw.
        let error: (any Error)?
    }

    /// What to tell the reader about a check a limit stopped.
    struct Notice {
        /// An error when the law went unchecked or unreported, and a warning
        /// when the engine has reported it broken.
        let severity: Issue.Severity
        /// The words.
        let text: String
    }

    /// How much work the check may do.
    let limits: PropertyLimits
    /// The inputs that held.
    private(set) var held = 0
    /// The last input that failed: the smallest found so far.
    private var failing: Value?
    /// The work after which shrinking stops; nil until the input drawn has
    /// been checked.
    private var shrinkingEnd: Duration?
    /// Whether the engine reported anything about the last input drawn.
    private var isReported = false
    /// Whether the limit on drawing stopped the check.
    private var isOutOfTime = false
    /// Whether the limit on shrinking stopped it.
    private var isCutShort = false
    /// The work done so far.
    private var clock = WorkClock(startingAt: .now())

    /// A check that has drawn nothing.
    init(limits: PropertyLimits) {
        self.limits = limits
    }

    /// Runs `body` and tells whether it failed. Its issues are recorded, a
    /// warning as an error: a law holds or it doesn't, and the engine would
    /// go on after a warning. An error it throws is returned, not recorded,
    /// for the engine to report.
    static func outcome(in test: Test, of body: () async throws -> Void) async -> Outcome {
        let latch = FirstFailureLatch()
        let handler = IssueHandlingTrait.compactMapIssues { issue in
            _ = latch.claim()
            var failure = issue
            failure.severity = .error
            return failure
        }
        nonisolated(unsafe) let unsafeBody = body
        do {
            try await handler.provideScope(for: test, testCase: Test.Case.current) {
                try await unsafeBody()
            }
        } catch {
            return Outcome(hasFailed: true, error: error)
        }
        return Outcome(hasFailed: latch.hasFailed, error: nil)
    }

    /// Whether another input may be drawn, which it then is. The first
    /// always may.
    mutating func mayDraw() -> Bool {
        isOutOfTime = clock.read(.now()) >= limits.drawing && held > 0
        shrinkingEnd = nil
        return isOutOfTime == false
    }

    /// Whether the input the engine gives may be checked: the one drawn
    /// always, and those it shrinks that to until the limit on shrinking.
    mutating func mayCheck() -> Bool {
        guard let shrinkingEnd, clock.read(.now()) >= shrinkingEnd else {
            return true
        }
        isCutShort = true
        return false
    }

    /// Takes in what checking `value` showed.
    mutating func note(_ value: Value, hasFailed: Bool) {
        if shrinkingEnd == nil {
            shrinkingEnd = clock.read(.now()) + limits.shrinking
        }
        if hasFailed {
            failing = value
        }
    }

    /// Ends the engine's work on one drawn input, where `hasReported` is
    /// whether it let an issue out: it holds a failing input's issues back
    /// until shrinking ends, and gives nothing when the test's time limit
    /// stops it first. Whether the input held.
    mutating func endDraw(hasReported: Bool) -> Bool {
        isReported = hasReported
        guard shrinkingEnd != nil, failing == nil else {
            return false
        }
        held += 1
        return true
    }

    /// The failing input whose own issues never got out, since a limit
    /// stopped the check.
    func unreported() -> Value? {
        isCutShort || isReported == false ? failing : nil
    }

    /// What to say about a check of `inputs` inputs that a limit stopped;
    /// nil when none did. `isCancelled` is whether the test's own time limit
    /// did.
    func notice(inputs: Int, isCancelled: Bool) -> Notice? {
        if let failing {
            guard isReported else {
                return Notice(
                    severity: .error,
                    text: "The law is broken: it fails for \(String(describingForTest: failing)). The test's time "
                        + "limit stopped the check before a smaller input or the seed was found."
                )
            }
            let seconds = limits.shrinking.components.seconds
            return isCutShort
                ? Notice(
                    severity: .warning,
                    text: "Shrinking stopped after \(seconds) seconds of work, so a smaller input may fail too."
                )
                : nil
        }
        guard isOutOfTime || isCancelled, held < inputs else {
            return nil
        }
        return Notice(
            severity: .error,
            text: "Out of time, and no broken law was found: \(held) of \(inputs) inputs were checked and all "
                + "held. The rest weren't checked."
        )
    }
}
