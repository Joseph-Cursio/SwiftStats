//
//  PropertyCheck+Limits.swift
//  SwiftStatsCoreTests
//
//  The `propertyCheck` every property in this target calls. Swift prefers
//  these to the engine's, which need default arguments the calls don't
//  give, so no property has to ask for them; a check of several generators
//  would get the engine's, so a property zips its generators into one. They
//  draw and shrink with the engine, one input a call, as the engine draws
//  them itself (each from a fresh seed), and add what the engine leaves out
//  (issue 68):
//  - The limit on a check counts its own work (`WorkClock`), not the wait
//    behind other tests, so waiting on a busy machine doesn't fail a law
//    that holds.
//  - Shrinking has a limit of its own, so a broken law is reported with its
//    clauses, its smallest input so far and its seed. Only the test's own
//    time limit can stop it before the seed is known, and the clauses and
//    the input are reported even then. The clauses come from checking the
//    input once more, as the engine does, so a law whose verdict changes
//    from run to run may be reported without them.
//  - A check that does run out of time says so, and that no input failed.
//  - A warning fails a law, as an error does.
//
//  A body must not suspend: its clock would then count the work of whatever
//  runs meanwhile, or miss its own (`WorkClock`).
//

import Foundation
import PropertyBased
import Testing

/// Checks `body` over `count` inputs drawn from `input`, as the engine's
/// `propertyCheck` does, within this process's limits.
func propertyCheck<InputValue, ResultValue>(
    count: Int,
    input: Generator<ResultValue, some Sequence<InputValue>>,
    perform body: (ResultValue) async throws -> Void
) async {
    await propertyCheck(count: count, input: input, limits: PBTBudget.limits, perform: body)
}

/// Checks `body` over as many inputs as the engine draws by itself, within
/// this process's limits.
func propertyCheck<InputValue, ResultValue>(
    input: Generator<ResultValue, some Sequence<InputValue>>,
    perform body: (ResultValue) async throws -> Void
) async {
    await propertyCheck(count: PBTBudget.engineRuns, input: input, limits: PBTBudget.limits, perform: body)
}

/// Checks `body` over `count` inputs drawn from `input`, within `limits`.
/// The first input is always checked. Under `.fixedSeed` every draw is the
/// same input, so one is drawn, as the engine does. What the check itself
/// reports is at the test's place.
func propertyCheck<InputValue, ResultValue>(
    count: Int,
    input: Generator<ResultValue, some Sequence<InputValue>>,
    limits: PropertyLimits,
    perform body: (ResultValue) async throws -> Void
) async {
    guard let test = Test.current else {
        preconditionFailure("a property is checked inside a test")
    }
    precondition(count >= 0, "count must be a non-negative number")
    PropertyRunOut.clear()
    var run = PropertyRun<ResultValue>(limits: limits)
    let inputs = test.traits.contains { $0 is FixedSeedTrait } ? min(count, 1) : count
    var isHolding = true
    while isHolding, run.held < inputs, run.mayDraw() {
        let engine = await PropertyRun<ResultValue>.outcome(in: test) {
            await PropertyBased.propertyCheck(
                count: 1,
                input: input,
                perform: { value in
                    guard run.mayCheck() else {
                        return
                    }
                    let outcome = await PropertyRun<ResultValue>.outcome(in: test) { try await body(value) }
                    run.note(value, hasFailed: outcome.hasFailed)
                    if let error = outcome.error {
                        throw error
                    }
                },
                sourceLocation: test.sourceLocation
            )
        }
        isHolding = run.endDraw(hasReported: engine.hasFailed)
    }
    if let failing = run.unreported() {
        let outcome = await PropertyRun<ResultValue>.outcome(in: test) { try await body(failing) }
        if let error = outcome.error {
            Issue.record(error, sourceLocation: test.sourceLocation)
        }
    }
    if let notice = run.notice(inputs: inputs, isCancelled: Task.isCancelled) {
        PropertyRunOut.note()
        Issue.record(
            Comment(rawValue: notice.text),
            severity: notice.severity,
            sourceLocation: test.sourceLocation
        )
    }
}
