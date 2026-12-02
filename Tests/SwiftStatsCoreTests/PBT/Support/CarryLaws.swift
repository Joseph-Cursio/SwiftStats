//
//  CarryLaws.swift
//  SwiftStatsCoreTests
//
//  The refusal postconditions every carry model checks (design §5.1),
//  given the reason a carry gave and the effects of the perturbations
//  applied: with no effect, no refusal (reflexivity, when nothing was
//  perturbed, and monotonicity, when only ignored perturbations were);
//  with any, a refusal (soundness), naming the first effect in the carry's
//  order (order). Each carry's suite turns the breaches into issues
//  (`report`), a few one by one and the rest counted.
//

import Testing

/// The refusal laws shared by the carry models.
enum CarryLaws {
    /// The most breaches a failing check records one by one; the rest are
    /// counted in one more issue.
    static let shownBreaches = 3

    /// Records an issue naming `subject`, in ASCII, for each of the first
    /// `shownBreaches` of `breaches`, and one counting the rest; whether
    /// there are none.
    static func report(_ breaches: [String], subject: String) -> Bool {
        for breach in breaches.prefix(shownBreaches) {
            Issue.record(Comment(rawValue: PBTTrace.ascii("\(subject): it \(breach)")))
        }
        if breaches.count > shownBreaches {
            Issue.record("\(subject) fails in \(breaches.count - shownBreaches) more ways")
        }
        return breaches.isEmpty
    }

    /// How `reason`, the refusal a carry gave after perturbations whose
    /// effects are `effects`, breaks the laws, one sentence each; none
    /// when it keeps them.
    static func breaches(reason: String?, effects: [CarryEffect]) -> [String] {
        switch (reason, CarryEffect.earliest(among: effects)) {
        case (nil, nil):
            return []

        case let (.some(reason), nil):
            return ["refused though nothing it compares changed: \(reason)"]

        case let (nil, .some(first)):
            return ["carried though \(first.testDescription) should refuse it"]

        case let (.some(reason), .some(first)):
            guard first.isNamed(by: reason) == false else {
                return []
            }
            return ["refused naming \"\(reason)\", not the first check that fails, \(first.testDescription)"]
        }
    }
}
