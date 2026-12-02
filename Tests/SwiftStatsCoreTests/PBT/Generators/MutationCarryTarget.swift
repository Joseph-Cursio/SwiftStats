//
//  MutationCarryTarget.swift
//  SwiftStatsCoreTests
//
//  The records of the Coverage fixture (`MutationCarrySamples`) the
//  mutation carry catalogue perturbs, by key: production records the
//  recorded run's mutants name, production records no mutant names, the
//  test record, and the record a production record added copies. Each
//  compared perturbation of a record of S's has its own target, so no two
//  compared perturbations of one set touch one record of S's; a held-side
//  command removes H's mutants naming a target, which edits H alone.
//

@testable import SwiftStatsCore

/// A record of the Coverage fixture.
enum MutationCarryTarget: CaseIterable, Sendable {
    /// `ProbeTests`' `addsAndDoubles()`, a test record.
    case addsAndDoubles
    /// `anyLarge(_:)` in `Nested.swift`, which mutants name beside other
    /// records of its file.
    case anyLarge
    /// `bomSecond()` in `Bom.swift`, named.
    case bomSecond
    /// `Counter.init()`, which no mutant names.
    case counterInit
    /// `describe(_: Int)` in `Overloads.swift`, named.
    case describeInt
    /// `Counter.doubled()`, named.
    case doubled
    /// `exeHelper(_:)` in `main.swift`, which a production record added
    /// copies.
    case exeHelper
    /// `fromHelper()` in `Dependency.swift`, named.
    case fromHelper
    /// `neverCalled()` in `Counter.swift`, named.
    case neverCalled
    /// `onlyKit()` in `Counter.swift`, named.
    case onlyKit
    /// `platform()` in `Overloads.swift`, named.
    case platform
    /// `secondSecret()`, the one record of `Secrets.swift` and the only
    /// one holding its file's mutants.
    case secondSecret
    /// `unlinked()` in `Unlinked.swift`, which no mutant names and a
    /// production record added last copies.
    case unlinked

    /// The target's key.
    var key: String {
        switch self {
        case .addsAndDoubles:
            return "ProbeTests::func addsAndDoubles()"

        case .anyLarge:
            return "Probe::func anyLarge(_: [Int]) -> Bool"

        case .bomSecond:
            return "Probe::func bomSecond() -> Int"

        case .counterInit:
            return "Probe::Counter::init()"

        case .describeInt:
            return "Probe::func describe(_: Int) -> String"

        case .doubled:
            return "Probe::Counter::func doubled() -> Int"

        case .exeHelper:
            return "Exe::func exeHelper(_: Int) -> Int"

        case .fromHelper:
            return "Probe::func fromHelper() -> Int"

        case .neverCalled:
            return "Probe::func neverCalled() -> Int"

        case .onlyKit:
            return "Probe::func onlyKit() -> Int"

        case .platform:
            return "Probe::func platform() -> String"

        case .secondSecret:
            return "Probe::func secondSecret() -> Int"

        case .unlinked:
            return "Unlinked::func unlinked() -> Int"
        }
    }

    /// Whether `record` is this target.
    func matches(_ record: FunctionRecord) -> Bool {
        record.key == key
    }
}
