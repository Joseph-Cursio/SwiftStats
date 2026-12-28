//
//  RawCouplingGen.swift
//  SwiftStatsCoreTests
//
//  Draws what SwiftCodeMetrics may give for one record (`RawCouplingCase`):
//  one of the table's three statuses or a text that is none, a quarter
//  each; a fan-out, parameter counts and shared state, each there most of
//  the time; five lists of names out of order; and the receiver kinds,
//  sometimes one short, with up to four kinds no release has.
//
//  Numbers and orders are places sorted by drawn keys, so every choice
//  shrinks toward the first status, every value there, lists of one name
//  and everything in its listed order.
//

import PropertyBased

/// Generators of SwiftCodeMetrics' raw values.
enum RawCouplingGen {
    /// The statuses the table has, and what each is to it. The unknown
    /// ones are in `unknownStatuses`.
    static let statuses: [(group: RawCouplingCase.StatusGroup, raw: String)] = [
        (.computed, "computed"),
        (.notApplicable, "not_applicable_kind"),
        (.needsModulePass, "needs_module_pass")
    ]
    /// Texts that are no status: the known one's near spellings, no text,
    /// and SwiftStats' own words for two of them.
    static let unknownStatuses = ["Computed", "computed ", "", "throughAccessors", "notApplicable"]
    /// The receiver kinds SwiftCodeMetrics has.
    static let kinds = ["self", "super", "T", "free", "implicit", ".", "chain", "?"]
    /// Receiver kinds it hasn't. `E` with a combining acute comes before
    /// `Fable` by code points, and after it in form C.
    static let unknownKinds = ["Fable", "E\u{301}cho", "", "Self", "self "]
    /// The most unknown kinds in one draw: assumed.
    static let mostUnknownKinds = 4
    /// A name only one list holds, for each of the five.
    static let ownNames = ["amount", "Basis", "crate", "Depot", "echo"]
    /// Names any list may hold.
    static let sharedNames = ["Fable", "alpha", "E\u{301}cho", "Zed", "f"]
    /// Two names equal in form C, which only their own scalars order.
    /// Synthetic: SwiftCodeMetrics collects names in a `Set<String>`,
    /// which takes the two for one.
    static let equalPair = ["\u{E9}", "e\u{301}"]
    /// How often the fan-out, and the parameter counts, are there.
    static let valueRate: Float = 0.8
    /// How often the shared state is there: more, since two labels need it.
    static let namesRate: Float = 0.85
    /// How often a list holds the equal pair.
    static let pairRate: Float = 0.2
    /// How often a receiver kind is left out.
    static let leftOutRate: Float = 0.3
    /// The values an unknown kind's decision takes.
    static let unknownChoices = 0...9
    /// The decision from which an unknown kind is there, with a count of 0:
    /// four in ten are there, half of them with 0.
    static let zeroFrom = 6
    /// The decision from which its count is its own value, not 0.
    static let countedFrom = 8
    /// The keys that order things. Assumed: a hundred values, so that ties,
    /// which keep the listed order, are rare.
    static let keyRange = 0...99
    /// How many numbers a fan-out has: five totals and eight kinds.
    static let fanOutNumbers = totalNumbers + kinds.count
    /// How many totals it has.
    static let totalNumbers = 5
    /// How many numbers the parameter counts have.
    static let parameterNumbers = 6
    /// A list's longest: its own name, the shared ones and the pair.
    static let longestList = 1 + sharedNames.count + equalPair.count

    /// What a draw counts for a computed record.
    static let computed = "a computed record"
    /// What it counts for one whose kind has no coupling.
    static let notApplicable = "a record with no coupling for its kind"
    /// What it counts for one the module pass left out.
    static let needsModulePass = "a record the module pass left out"
    /// What it counts for an unknown status.
    static let unknownStatus = "an unknown status"
    /// What it counts for an unknown receiver kind.
    static let unknownKind = "an unknown receiver kind"
    /// What it counts for one with a count of 0.
    static let unknownZero = "an unknown receiver kind with a count of 0"
    /// What it counts when form C would order its unknown kinds otherwise.
    static let unknownOrder = "unknown receiver kinds that form C orders otherwise"
    /// What it counts when a receiver kind SwiftCodeMetrics has isn't given.
    static let kindLeftOut = "a receiver kind left out"
    /// What it counts when a list that is kept holds the equal pair.
    static let keptPair = "a pair equal in form C in a kept list"
    /// What it counts when a record that keeps its values lacks one.
    static let valueLeftOut = "a kept record without one of its values"
    /// What it counts when a fan-out is given and not kept.
    static let fanOutDropped = "a fan-out given and not kept"

    /// The raw status, and what it is to the table.
    static let status = zip(
        Gen<Int>.value(in: 0...statuses.count),
        Pick.element(of: unknownStatuses)
    )
    .map { place, unknown in
        place < statuses.count ? statuses[place] : (group: RawCouplingCase.StatusGroup.unknown, raw: unknown)
    }

    /// The five lists of names.
    static let names = zip(
        Gen<Int>.value(in: 0...sharedNames.count),
        Gen.bool(pairRate),
        keys(longestList)
    )
    .array(of: ownNames.count)
    .map { lists in
        zip(ownNames, lists).map { own, drawn in
            let (shared, hasPair, places) = drawn
            let list = [own] + sharedNames.prefix(shared) + (hasPair ? equalPair : [])
            return order(Array(places.prefix(list.count))).map { list[$0] }
        }
    }

    /// The receiver kinds SwiftCodeMetrics hasn't, each there or not.
    static let unknownReceivers = Gen<Int>.value(in: unknownChoices).array(of: unknownKinds.count).map { choices in
        zip(unknownKinds, choices)
            .filter { $0.1 >= zeroFrom }
            .prefix(mostUnknownKinds)
            .map { kind, choice in RawCouplingCase.Receiver(kind: kind, count: choice < countedFrom ? 0 : choice) }
    }

    /// One record's raw values.
    static let drawn = zip(
        status,
        zip(keys(fanOutNumbers), Gen.bool(1 - valueRate)),
        zip(keys(parameterNumbers), Gen.bool(1 - valueRate)),
        zip(names, Gen.bool(1 - namesRate)),
        zip(Gen<Int>.value(in: kinds.indices), Gen.bool(leftOutRate)),
        unknownReceivers
    )
    .map { status, fanOut, parameters, names, leftOut, unknown in
        // Each number from 1 up, once: 0 is what a kind left out gives.
        let numbers = order(fanOut.0).map { $0 + 1 }
        let known = zip(kinds, numbers).enumerated()
            .filter { place, _ in leftOut.1 == false || place != leftOut.0 }
            .map { RawCouplingCase.Receiver(kind: $0.element.0, count: $0.element.1) }
        let totals = Array(numbers.suffix(from: kinds.count))
        return RawCouplingCase(
            group: status.group,
            status: status.raw,
            totals: fanOut.1 ? nil : Self.totals(totals),
            parameters: parameters.1 ? nil : RawCouplingCase.Counts(numbers: order(parameters.0).map { $0 + 1 }),
            lists: names.1 ? nil : RawCouplingCase.Lists(names: names.0),
            receivers: known + unknown
        )
    }

    /// Keys that order `count` things.
    static func keys(_ count: Int) -> Generator<[Int], AnySequence<Any>> {
        Gen<Int>.value(in: keyRange).array(of: count).eraseToAny()
    }

    /// The places of `keys`, in the keys' order; places with one key keep
    /// theirs.
    static func order(_ keys: [Int]) -> [Int] {
        keys.indices.sorted { (keys[$0], $0) < (keys[$1], $1) }
    }

    /// Fan-out's five numbers from `numbers`, which holds five.
    static func totals(_ numbers: [Int]) -> RawCouplingCase.Totals {
        var left = numbers[...]
        return RawCouplingCase.Totals(
            headline: left.removeFirst(),
            implicitMember: left.removeFirst(),
            chained: left.removeFirst(),
            baseNames: left.removeFirst(),
            macros: left.removeFirst()
        )
    }

    /// What a draw counts for a status of `group`.
    static func label(of group: RawCouplingCase.StatusGroup) -> String {
        switch group {
        case .computed:
            computed

        case .needsModulePass:
            needsModulePass

        case .notApplicable:
            notApplicable

        case .unknown:
            unknownStatus
        }
    }

    /// The classes `drawn` falls in, by its decisions alone.
    static func labels(of drawn: RawCouplingCase) -> [String] {
        let unknown = drawn.receivers.filter { kinds.contains($0.kind) == false }
        let given = [drawn.totals != nil, drawn.parameters != nil, drawn.lists != nil]
        let lists = drawn.lists?.names ?? []
        let reached = [
            (unknownKind, unknown.isEmpty == false),
            (unknownZero, unknown.map(\.count).contains(0)),
            (unknownOrder, unknown.contains { $0.kind == "Fable" } && unknown.contains { $0.kind == "E\u{301}cho" }),
            (kindLeftOut, drawn.receivers.count - unknown.count < kinds.count),
            (keptPair, drawn.isKept && lists.contains { $0.contains(equalPair[0]) }),
            (valueLeftOut, drawn.isKept && given.contains(false)),
            (fanOutDropped, drawn.group == .notApplicable && drawn.totals != nil)
        ]
        return [label(of: drawn.group)] + reached.filter(\.1).map(\.0)
    }
}
